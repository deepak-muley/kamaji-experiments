# Cluster API

Cluster API creates machines. Kamaji, used as the control-plane provider, means those machines are workers only. The API server, scheduler, and controller-manager stay pods in the management cluster.

```mermaid
flowchart TB
  subgraph mgmt ["Management cluster"]
    core["CAPI core"]
    kcp["Kamaji control-plane provider"]
    infra["Infrastructure provider<br/>vSphere, Nutanix, AWS, …"]
    pods["TenantControlPlane pods"]
    core --> kcp
    kcp --> pods
  end
  subgraph machines ["Infrastructure the provider owns"]
    w["Worker machines"]
  end
  infra --> w
  w -->|"kubeadm join"| pods
```

A normal Cluster API cluster also has control-plane machines and a `KubeadmControlPlane`. Those are the objects this layout does not create.

This repo's Kind lab is the other layout: a `TenantControlPlane` and no Cluster API at all. Kind cannot supply vSphere, Prism, or cloud machines, so the scripts do not install `clusterctl`.

## Install

Kamaji is already on the management cluster. Then:

```bash
clusterctl init --control-plane kamaji --infrastructure vsphere
```

Swap `vsphere` for the infrastructure you have (`nutanix`, `aws`, `azure`, `openstack`, …). That installs Cluster API core in `capi-system`, the kubeadm bootstrap provider in `capi-kubeadm-bootstrap-system`, and the Kamaji control-plane provider in `kamaji-system`.

Provider [v0.20.0](https://github.com/clastix/cluster-api-control-plane-provider-kamaji/releases/tag/v0.20.0) (2 June 2026) speaks the Cluster API v1beta2 contract and serves `KamajiControlPlane` as `controlplane.cluster.x-k8s.io/v1alpha2`. The open-source release does not reconcile clusters created on the older v1beta1 contract. Conversion between those contracts is on Clastix's stable channel, not the edge artifacts. The [website API reference](https://kamaji.clastix.io/reference/api/) still shows `v1alpha1`. Check the CRD you actually installed:

```bash
kubectl get crd kamajicontrolplanes.controlplane.cluster.x-k8s.io \
  -o jsonpath='{.spec.versions[*].name}{"\n"}'
```

From v0.12.0 the provider follows Kamaji's edge channel rather than a pinned stable Kamaji release. The same commercial-support note as the rest of this repo applies.

## The objects

`Cluster.spec.controlPlaneRef` points at a `KamajiControlPlane`. `Cluster.spec.infrastructureRef` points at the provider's cluster object (`VSphereCluster`, `NutanixCluster`, `AWSCluster`, …). Workers are a `MachineDeployment` whose bootstrap is a `KubeadmConfigTemplate` and whose infrastructure is that provider's machine template.

```yaml
apiVersion: cluster.x-k8s.io/v1beta1
kind: Cluster
metadata:
  name: payments
spec:
  controlPlaneRef:
    apiVersion: controlplane.cluster.x-k8s.io/v1beta1
    kind: KamajiControlPlane
    name: payments
  infrastructureRef:
    apiVersion: infrastructure.cluster.x-k8s.io/v1beta1
    kind: VSphereCluster
    name: payments
---
apiVersion: controlplane.cluster.x-k8s.io/v1alpha2
kind: KamajiControlPlane
metadata:
  name: payments
spec:
  dataStoreName: default
  version: v1.33.0
  replicas: 2
  addons:
    coreDNS: {}
    kubeProxy: {}
    konnectivity: {}
  network:
    serviceType: LoadBalancer
```

The `controlPlaneRef` apiVersion in the provider's own examples is `v1beta1` even when the object is `v1alpha2`. Required spec fields are `version` and, in practice, `dataStoreName`. `replicas` defaults to 2. There is no control-plane `MachineDeployment`.

CNI and CSI are still yours. The Helm addon provider ([CAAPH](https://github.com/kubernetes-sigs/cluster-api-addon-provider-helm)) is the usual way to install them after the API is up. When the infrastructure has a cloud-controller-manager, set `--cloud-provider=external` on the control-plane components. That CCM runs on workers: there is no control-plane node to schedule it on.

## Endpoint quirks

Several providers want a control-plane VIP because they were written for control-plane VMs. Kamaji's VIP is the Service in front of the pods. With a load balancer on the management cluster (MetalLB in this lab), the provider often patches the infrastructure object's endpoint from that Service. Without one, you set the address and port on both sides before apply.

| Provider | What has to line up |
|---|---|
| Nutanix, >= 1.2.4 | A LoadBalancer lets Kamaji patch `NutanixCluster.spec.controlPlaneEndpoint`. Otherwise `KamajiControlPlane.spec.network.address` and that host must match, and `Cluster.spec.clusterNetwork.apiServerPort` must match the port. Clear the Nutanix CCM `nodeSelector` so it can run on workers. |
| Metal³, >= 1.4.0 | `KamajiControlPlane.spec.network.serviceAddress` must already equal `Metal3Cluster.spec.controlPlaneEndpoint.host`. The port must equal `Cluster.spec.clusterNetwork.apiServerPort`. |
| Equinix / Packet, >= 0.7.2 | Annotate the `PacketCluster` with `cluster.x-k8s.io/managed-by: kamaji` so the provider's VIP manager does not create a second endpoint. |
| OpenStack, >= 0.8.0 | If workers cannot reach the cluster that runs Cluster API, run Kamaji on a cluster they can reach and set `KamajiControlPlane.spec.deployment.externalClusterReference`. The OpenStack guide turns on the `ExternalClusterReference` feature gates for that. |

The management cluster and the workers do not have to be on the same cloud. Workers only need a path to the API Service, direct or outbound through Konnectivity.

## Providers with a version pin

From the [provider README](https://github.com/clastix/cluster-api-control-plane-provider-kamaji). Each link is that repo's technical-considerations note. The [Kamaji docs site](https://kamaji.clastix.io/cluster-api/other-providers/) also names Google Cloud; the README table does not pin a Google provider version.

| Infrastructure | Minimum tested |
|---|---|
| [AWS](https://github.com/clastix/cluster-api-control-plane-provider-kamaji/blob/master/docs/providers-aws.md) | v2.4.0 |
| [Azure](https://github.com/clastix/cluster-api-control-plane-provider-kamaji/blob/master/docs/providers-azure.md) | v1.18.0 |
| [Beskar7](https://github.com/clastix/cluster-api-control-plane-provider-kamaji/blob/master/docs/providers-beskar7.md) | v0.9.0 |
| [Equinix / Packet](https://github.com/clastix/cluster-api-control-plane-provider-kamaji/blob/master/docs/providers-packet.md) | v0.7.2 |
| [Hetzner (Syself)](https://github.com/clastix/cluster-api-control-plane-provider-kamaji/blob/master/docs/providers-hetzner.md) | v1.0.0-beta.30 |
| [IONOS Cloud](https://github.com/clastix/cluster-api-control-plane-provider-kamaji/blob/master/docs/providers-ionoscloud.md) | v0.3.0 |
| [KubeVirt](https://github.com/clastix/cluster-api-control-plane-provider-kamaji/blob/master/docs/providers-kubevirt.md) | 0.1.7 |
| [Metal³](https://github.com/clastix/cluster-api-control-plane-provider-kamaji/blob/master/docs/providers-metal3.md) | 1.4.0 |
| [metal-stack](https://github.com/clastix/cluster-api-control-plane-provider-kamaji/blob/master/docs/providers-metal-stack.md) | 0.8.0 |
| [Nutanix (CAPX)](https://github.com/clastix/cluster-api-control-plane-provider-kamaji/blob/master/docs/providers-nutanix.md) | 1.2.4 |
| [OpenStack](https://github.com/clastix/cluster-api-control-plane-provider-kamaji/blob/master/docs/providers-openstack.md) | 0.8.0 |
| [OUTSCALE](https://github.com/clastix/cluster-api-control-plane-provider-kamaji/blob/master/docs/providers-osc.md) | v1.2.0 |
| [Proxmox (IONOS)](https://github.com/clastix/cluster-api-control-plane-provider-kamaji/blob/master/docs/providers-proxmox.md) | v0.6.0 |
| [Tinkerbell](https://github.com/clastix/cluster-api-control-plane-provider-kamaji/blob/master/docs/providers-tinkerbell.md) | v0.5.2 |
| [vSphere](https://github.com/clastix/cluster-api-control-plane-provider-kamaji/blob/master/docs/providers-vsphere.md) | 1.7.0 |

Nutanix here is [cluster-api-provider-nutanix](https://github.com/nutanix-cloud-native/cluster-api-provider-nutanix), not NKP. NKP uses that provider for Nutanix machines and still builds a kubeadm control plane. See [NKP](nkp.md).
