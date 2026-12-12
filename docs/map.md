# At a glance

The other pages are the detail. This page is the picture.

## One management cluster, many APIs

```mermaid
flowchart TB
  subgraph mgmt ["Management cluster — you run this"]
    k["Kamaji controller"]
    ds["DataStore<br/>etcd, MySQL, or Postgres"]
    tcp["TenantControlPlane pods<br/>apiserver, scheduler,<br/>controller-manager, konnectivity"]
    k --> tcp
    tcp --> ds
  end
  lb["Service per tenant<br/>LoadBalancer, NodePort, or ClusterIP"]
  tcp --> lb
  subgraph workers ["Tenant machines — not the management nodes"]
    n["Workers"]
  end
  n -->|"kubeadm join, outbound"| lb
  tcp -->|"Konnectivity: exec, logs, metrics"| n
```

The Kind lab stops at the Service. `kubectl get nodes` on the tenant is empty on purpose. A second tenant is a second API. `./scripts/test-isolation.sh` checks that.

## Who owns which piece

```mermaid
flowchart LR
  subgraph kamaji ["Kamaji"]
    a["API server, scheduler,<br/>controller-manager"]
    b["Certificates, version, replicas"]
    c["CoreDNS, kube-proxy,<br/>Konnectivity when enabled"]
  end
  subgraph yours ["You, Cluster API, or NKP"]
    d["Worker machines"]
    e["CNI and CSI"]
    f["Datastore backup"]
    g["The management cluster"]
  end
```

Deleting a TenantControlPlane deletes that tenant's API. It does not delete other tenants, and the tenant kubeconfig does not point at the management cluster.

## Three ways the workers show up

```mermaid
flowchart TB
  q["Where do the machines come from?"]
  q --> s["Standalone — this repo"]
  q --> c["Cluster API infrastructure provider"]
  q --> n["NKP"]
  s --> s2["TenantControlPlane<br/>join later with kubeadm or yaki"]
  c --> c2["KamajiControlPlane<br/>MachineDeployments are workers only<br/>no control-plane VMs"]
  n --> n2["NKP builds full clusters<br/>KubeadmControlPlane and control-plane VMs"]
  n2 --> n3["Install Kamaji on one of those clusters<br/>or attach a Kamaji tenant on Ultimate"]
```

The middle branch is [Cluster API](capi.md). The right branch is [NKP](nkp.md). NKP does not swap its control plane for Kamaji.

## Which tool matches the isolation

```mermaid
flowchart TD
  start["What the tenant needs"]
  start --> ns["A namespace and RBAC"]
  start --> shared["A virtual cluster on shared workers"]
  start --> api["Its own API and cluster-admin"]
  ns --> capsule["Capsule"]
  shared --> vcluster["vCluster"]
  api --> host["Many APIs, you host them: Kamaji"]
  api --> full["Full clusters, VM control planes: NKP or kubeadm"]
  api --> hyper["Someone else hosts the API: EKS, GKE, AKS"]
  host --> machines{"Workers declarative too?"}
  machines -->|no| tcp["TenantControlPlane"]
  machines -->|yes| kcp["KamajiControlPlane + an infra provider"]
```

## Open a long page only for that topic

| You want | Page |
|---|---|
| What the scripts install, and Mac networking | [Kind lab](kind-lab.md) |
| Pods, DataStores, Konnectivity, certificates | [Architecture](architecture.md) |
| Capsule, vCluster, Gardener, hyperscalers | [When to use it](when-to-use.md) |
| `clusterctl` and infrastructure providers | [Cluster API](capi.md) |
| Konvoy, Kommander, and where Kamaji fits | [NKP](nkp.md) |
| Upgrades, backup, GitOps, release channels | [Operations](operations.md) |
| How a Kubernetes-as-a-service is shaped | [Managed Kubernetes](managed-kubernetes.md) |
| The 100-control-plane benchmark | [Scale](scalability.md) |
| Source links | [References](references.md) |
