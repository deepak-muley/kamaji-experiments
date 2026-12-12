# NKP

Nutanix Kubernetes Platform already uses Cluster API. Its control plane is kubeadm on machines, not Kamaji pods. Kamaji does not replace `nkp create cluster`. It sits beside NKP in one of the two ways below.

Versions below are from the NKP 2.18 and 2.19 docs on the Nutanix portal (updated December 2026).

## In short

Kamaji is for many real Kubernetes clusters without a stack of control-plane virtual machines per cluster. Each tenant gets its own API server, its own Kubernetes version, and cluster-admin. Those API servers run as pods in one management cluster you operate. The tenant's workers join that API and belong only to that tenant. [When to use it](when-to-use.md) is the longer choice against Capsule, vCluster, and the hyperscalers.

`KamajiControlPlane` is how Cluster API asks for that. It stands where `KubeadmControlPlane` would stand. On Nutanix, [cluster-api-provider-nutanix](https://github.com/nutanix-cloud-native/cluster-api-provider-nutanix) still creates the worker VMs (`NutanixCluster`, `NutanixMachineTemplate`). It does not run the API server, the scheduler, the controller-manager, or etcd. Those stay pods. The worker VMs kubeadm-join them.

NKP uses that same Nutanix provider and the other half of the choice. A managed cluster is `KubeadmControlPlane` plus control-plane VMs plus workers. `KamajiControlPlane` is not an NKP cluster type.

## What NKP already is

```mermaid
flowchart TB
  subgraph nkp ["NKP management cluster — self-managed"]
    konvoy["Konvoy<br/>Cluster API + KubeadmControlPlane"]
    komm["Kommander<br/>UI, policy, platform apps"]
  end
  subgraph built ["Clusters Konvoy creates"]
    mgd["Managed cluster<br/>control-plane VMs + workers"]
  end
  konvoy --> mgd
  komm -->|"platform apps"| mgd
  ext["Attached cluster — Ultimate only<br/>lifecycle stays outside NKP"]
  komm -->|"applications only"| ext
```

Three products, one platform:

| Piece | Job |
|---|---|
| Konvoy | Cluster lifecycle. Cluster API, CNI, CSI, autoscaler, cert-manager, load balancers. |
| Kommander | Fleet management. UI, policy, observability. FluxCD for applications on Ultimate. |
| Nutanix Image Builder | Machine images the Cluster API nodes boot from. |

Cluster types, from the [2.19 cluster-types page](https://portal.nutanix.com/page/documents/details?targetId=Nutanix-Kubernetes-Platform-v2_19:top-nkp-cluster-types-c.html):

| Type | Who creates it | Who owns lifecycle |
|---|---|---|
| Management | NKP, and it manages itself | NKP. Keep workloads off it once you have other clusters. |
| Managed | The management cluster, via Cluster API | NKP, including infrastructure. |
| Attached | Something else. Ultimate only. | Not NKP. Kommander manages applications. |

A create prints a `KubeadmControlPlane` and control-plane machines, plus worker `MachineDeployments`. Pre-provisioned infrastructure is the same shape: you supply host addresses, Konvoy still writes `KubeadmControlPlane`.

Infrastructure the product will provision, from the [2.18 providers page](https://portal.nutanix.com/page/documents/details?targetId=Nutanix-Kubernetes-Platform-v2_18:top-infrastructure-providers-c.html): Nutanix on every edition; AWS, Azure, and vSphere when the edition allows another provider. Starter is Nutanix only. Pro is one provider, many clusters. Ultimate is several providers, plus attach. The [2.18 concepts page](https://portal.nutanix.com/page/documents/details?targetId=Nutanix-Kubernetes-Platform-v2_18:top-nkp-concepts-terms-c.html) says the Nutanix provider and the EKS provider use Cilium, and the other providers use Calico.

## One hundred managed clusters

One hundred is a shape, not an NKP limit this page measured. The NKP management cluster stays one cluster. Konvoy creates the hundred. Kommander puts platform applications on them. Each of the hundred is a full cluster: its own `KubeadmControlPlane`, its own control-plane VMs, its own workers. Kamaji is not in this picture. The management cluster is for Konvoy and Kommander. The [cluster-types page](https://portal.nutanix.com/page/documents/details?targetId=Nutanix-Kubernetes-Platform-v2_19:top-nkp-cluster-types-c.html) says to keep workloads off it once other clusters exist.

```mermaid
flowchart TB
  subgraph mgmt ["NKP management cluster — one, self-managed"]
    konvoy["Konvoy<br/>Cluster API + KubeadmControlPlane"]
    komm["Kommander<br/>platform apps on every managed cluster"]
  end
  subgraph fleet ["100 managed clusters, same shape"]
    c1["001"]
    c2["002"]
    cmid["003 … 099"]
    c100["100"]
  end
  konvoy -->|"creates each cluster and owns its lifecycle"| c1
  konvoy --> c2
  konvoy --> cmid
  konvoy --> c100
  komm -->|"applications"| c1
  komm --> c100
```

Inside any one of those hundred:

```mermaid
flowchart TB
  subgraph one ["One managed cluster"]
    kcp["KubeadmControlPlane"]
    cp["Control-plane VMs<br/>API server and etcd on the machines"]
    md["Worker MachineDeployment"]
    w["Worker VMs"]
    kcp --> cp
    md --> w
    w -->|"kubeadm join"| cp
  end
```

### The same count, as Kamaji tenants

One hundred Kamaji APIs are not one hundred NKP managed clusters. They are one hundred separate clusters whose control-plane pods run on one cluster. Workers stay dedicated to one tenant. The `DataStore` in the drawing is one shared etcd unless you pool stores or give a tenant its own. That split, and how one etcd held this count in the published run, is [Scale](scalability.md). The run was on EKS, not on NKP. Nothing here says NKP has been measured at that size.

If the cluster that hosts Kamaji is itself an NKP managed cluster, the NKP management cluster owns that one cluster. It does not own the hundred APIs. On Ultimate, Kommander can attach each tenant and manage applications. The `TenantControlPlane` lifecycle stays with Kamaji. Nutanix workers, when you use `KamajiControlPlane`, come from a second Cluster API on the Kamaji cluster, not from Konvoy.

```mermaid
flowchart TB
  subgraph nkp ["NKP management cluster"]
    konvoy["Konvoy"]
    komm["Kommander, Ultimate"]
  end
  subgraph host ["One dedicated NKP managed cluster"]
    kamaji["Kamaji"]
    ds["DataStore"]
    apis["TenantControlPlane 001 … 100<br/>API pods, no control-plane VMs"]
    kamaji --> apis
    apis --> ds
  end
  subgraph nutanix ["Nutanix worker VMs, one set per tenant"]
    w["workers 001 … 100<br/>join the tenant API"]
  end
  konvoy -->|"lifecycle of this one cluster"| kamaji
  apis --> w
  komm -.->|"applications only"| apis
```

Path A below is this layout. Path B is the same pods and the same Nutanix workers with no NKP create at all. You can still attach those clusters to Ultimate afterwards.

## Where Kamaji fits

```mermaid
flowchart TB
  subgraph pathA ["Path A — NKP cluster hosts Kamaji"]
    nkpA["NKP managed cluster<br/>full kubeadm control plane, CSI, load balancer"]
    kamajiA["Kamaji installed on that cluster"]
    tenants["Many TenantControlPlane pods"]
    nkpA --> kamajiA --> tenants
  end
  subgraph pathB ["Path B — CAPX workers, no NKP create"]
    capi["Your management cluster<br/>Kamaji + clusterctl"]
    workers["Nutanix worker VMs only"]
    capi --> workers
  end
  ultimate["NKP Ultimate attach<br/>apps and policy, not control-plane lifecycle"]
  tenants -.-> ultimate
  workers -.-> ultimate
```

### Path A — an NKP cluster is the Kamaji management cluster

Create one NKP managed cluster and install Kamaji on it with the Helm install in [Operations](operations.md). That cluster needs what the chart needs: cert-manager (NKP already brings it), a CSI driver for the bundled etcd or an external datastore, and a load balancer if tenant APIs use `Service` type `LoadBalancer`.

Use a dedicated managed cluster. The NKP management cluster already runs Konvoy and Kommander. Putting every tenant API there ties them to that failure domain.

Workers for those tenants join with kubeadm, or with a Cluster API install **on the Kamaji cluster** as in [Cluster API](capi.md). That is a second Cluster API. It is not the Konvoy controllers on the NKP management cluster.

On Ultimate, attach each tenant. Kommander then manages applications. The `TenantControlPlane` lifecycle stays with Kamaji. Attached clusters do not get infrastructure lifecycle from NKP.

### Path B — Nutanix workers, Kamaji control plane, NKP not in the create

Clastix documents this combination in [Kamaji and Nutanix](https://github.com/clastix/cluster-api-control-plane-provider-kamaji/blob/master/docs/providers-nutanix.md). That note uses [cluster-api-provider-nutanix](https://github.com/nutanix-cloud-native/cluster-api-provider-nutanix) for `NutanixCluster` and `NutanixMachineTemplate`, `KamajiControlPlane` for the API, and a worker `MachineDeployment`. The `clusterctl` tree printed there has workers and no control-plane machines. The provider [README](https://github.com/clastix/cluster-api-control-plane-provider-kamaji/blob/master/README.md) lists that provider at CAPX >= 1.2.4. The [Kamaji docs site](https://kamaji.clastix.io/cluster-api/other-providers/) names Nutanix and sends you to that repository for the notes.

It is not an NKP cluster type. The [NKP 2.19 cluster-types page](https://portal.nutanix.com/page/documents/details?targetId=Nutanix-Kubernetes-Platform-v2_19:top-nkp-cluster-types-c.html) lists Management, Managed, and Attached. That page requires a Nutanix login. No type on it is a Kamaji control plane.

No single page prints the init line below. It is the two public commands combined. The [Kamaji control-plane provider guide](https://kamaji.clastix.io/cluster-api/control-plane-provider/) shows `clusterctl init --control-plane kamaji`, then the infrastructure provider of choice. CAPX's public [getting started](https://opendocs.nutanix.com/capx/latest/getting_started/) shows `clusterctl init -i nutanix`, and `-i` is `--infrastructure`. On a cluster you run:

```bash
clusterctl init --control-plane kamaji --infrastructure nutanix
```

[clusterctl init](https://cluster-api.sigs.k8s.io/reference/clusterctl/commands/init) adds the kubeadm control-plane provider only when you do not pass `--control-plane`. Passing `kamaji` leaves the control plane as pods. CAPX's own generate example still passes `--control-plane-machine-count` and a `CONTROL_PLANE_ENDPOINT_IP`. That example is kubeadm on VMs. The workers-only manifests are the Clastix note.

Endpoint and CCM are in that same Clastix note, and summarized in [Cluster API](capi.md). With a load balancer, Kamaji patches `NutanixCluster.spec.controlPlaneEndpoint`. Otherwise `KamajiControlPlane.spec.network.address` must equal `NutanixCluster.spec.controlPlaneEndpoint.host`, and `Cluster.spec.clusterNetwork.apiServerPort` must equal the port. The note sets the Nutanix CCM `nodeSelector` to empty so it can run on workers, because there is no control-plane node. CAPX's getting started says the CCM is mandatory from CAPX v1.3.0. That page's install path is still the control-plane-VM layout.

Attach afterwards the same way as any other cluster created outside NKP. The cluster-types page says an Attached cluster is Ultimate only, created outside NKP, and NKP manages its applications while the lifecycle stays outside.

| What the page actually says | Page |
|---|---|
| `NutanixCluster` + `KamajiControlPlane` + worker `MachineDeployment`; endpoint matching; CCM `nodeSelector: ''` | [Kamaji and Nutanix](https://github.com/clastix/cluster-api-control-plane-provider-kamaji/blob/master/docs/providers-nutanix.md) |
| CAPX >= 1.2.4 in the supported-provider table | [Provider README](https://github.com/clastix/cluster-api-control-plane-provider-kamaji/blob/master/README.md) |
| Nutanix named as an infrastructure provider | [Other infra providers](https://kamaji.clastix.io/cluster-api/other-providers/) |
| `clusterctl init --control-plane kamaji` | [Kamaji control-plane provider](https://kamaji.clastix.io/cluster-api/control-plane-provider/) |
| `clusterctl init -i nutanix`; CCM required from v1.3.0; generate flow still creates control-plane machines | [CAPX getting started](https://opendocs.nutanix.com/capx/latest/getting_started/) |
| `--infrastructure` and `--control-plane`; kubeadm control plane is skipped when `--control-plane` is set | [clusterctl init](https://cluster-api.sigs.k8s.io/reference/clusterctl/commands/init) |
| Management, Managed, Attached. Attached is Ultimate only and keeps its own lifecycle. Portal login. | [NKP 2.19 cluster types](https://portal.nutanix.com/page/documents/details?targetId=Nutanix-Kubernetes-Platform-v2_19:top-nkp-cluster-types-c.html) |

## Leave Konvoy's control plane alone

Do not edit an NKP `Cluster` so `controlPlaneRef` points at a `KamajiControlPlane`. Konvoy created a `KubeadmControlPlane`, control-plane machines, a control-plane VIP on that infrastructure, and an image-builder image. Upgrades and machine health checks assume those objects. Installing the Kamaji control-plane provider next to Konvoy on the NKP management cluster puts two control-plane controllers on the same CAPI core.
