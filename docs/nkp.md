# NKP

Nutanix Kubernetes Platform already uses Cluster API. Its control plane is kubeadm on machines, not Kamaji pods. Kamaji does not replace `nkp create cluster`. It sits beside NKP in one of the two ways below.

Versions below are from the NKP 2.18 and 2.19 docs on the Nutanix portal (updated December 2026).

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

[cluster-api-provider-nutanix](https://github.com/nutanix-cloud-native/cluster-api-provider-nutanix) plus `KamajiControlPlane` is the combination Clastix documents. It is not an NKP cluster type. `clusterctl init --control-plane kamaji --infrastructure nutanix` on a cluster you run, then workers only. The endpoint and CCM notes are in [Cluster API](capi.md). You can attach the result to Ultimate afterwards, same as any other outside cluster.

## Leave Konvoy's control plane alone

Do not edit an NKP `Cluster` so `controlPlaneRef` points at a `KamajiControlPlane`. Konvoy created a `KubeadmControlPlane`, control-plane machines, a control-plane VIP on that infrastructure, and an image-builder image. Upgrades and machine health checks assume those objects. Installing the Kamaji control-plane provider next to Konvoy on the NKP management cluster puts two control-plane controllers on the same CAPI core.
