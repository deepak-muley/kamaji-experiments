# Architecture

Kamaji is a controller. You install it in a management cluster you already have. Creating a cluster is creating a `TenantControlPlane` object. The controller runs kubeadm's job as pods: certificates, static-pod-equivalent Deployments, kubeconfig Secrets, and the datastore prefix for that tenant.

```mermaid
flowchart LR
  subgraph mgmt ["Management cluster"]
    op["Kamaji controller"]
    ds["DataStore<br/>etcd, MySQL, or Postgres"]
    tcp["TenantControlPlane pod<br/>apiserver, scheduler,<br/>controller-manager,<br/>konnectivity-server"]
    op --> tcp
    tcp --> ds
  end
  subgraph workers ["Tenant machines"]
    nodes["Workers<br/>VM, bare metal, cloud, edge"]
  end
  nodes -->|"kubeadm join, outbound"| tcp
  tcp -->|"exec, logs, metrics<br/>Konnectivity tunnel"| nodes
```

The management cluster can be Kind (this repo), EKS, or an on-prem cluster. The tenant workers are not scheduled onto it. In the Kind lab there are no workers, so the API comes up with an empty node list.

## One hundred separate clusters

One hundred tenants are one hundred clusters. Each one has its own API server, its own Kubernetes version, and cluster-admin on that API only. Tenant 7 cannot list tenant 8's namespaces. `./scripts/test-isolation.sh` checks the two-tenant case of that.

The management cluster is the only cluster they share, and they share it as a place to run pods. All one hundred control planes are Deployments on that cluster. The worker machines are not. Each tenant's machines join only that tenant's API. A node in tenant 7 is not a node in tenant 8, and it is not a node of the management cluster. Carving tenants out of one shared worker pool is the virtual-cluster shape. [When to use it](when-to-use.md) names that vCluster.

```mermaid
flowchart TB
  subgraph mgmt ["One management cluster"]
    k["Kamaji"]
    t1["API 001"]
    t2["API 002"]
    tmid["APIs 003 … 099"]
    t100["API 100"]
    ds["DataStore<br/>one shared etcd, by default"]
    k --> t1
    k --> t2
    k --> tmid
    k --> t100
    t1 --> ds
    t2 --> ds
    tmid --> ds
    t100 --> ds
  end
  w1["Workers 001"]
  w100["Workers 100"]
  t1 --> w1
  t100 --> w100
```

etcd in that drawing is one cluster. Every tenant's objects live in it, under that tenant's prefix, with that tenant's client certificate. How that holds 100, and when you stop sharing it, is [Scale](scalability.md). The datastore section below is the mechanism.

## Custom resources

The Kamaji chart installs three CRDs, all `kamaji.clastix.io/v1alpha1`. `./scripts/up.sh` installs that chart. `./scripts/status.sh` prints every CRD whose group is `kamaji.clastix.io`.

| Kind | CRD | Scope | Role |
|---|---|---|---|
| `TenantControlPlane` (`tcp`) | `tenantcontrolplanes.kamaji.clastix.io` | Namespace | One tenant control plane: version, replicas, Service type, addons, datastore |
| `DataStore` | `datastores.kamaji.clastix.io` | Cluster | Where tenant state is stored, and which tenants use it |
| `KubeconfigGenerator` (`kc`) | `kubeconfiggenerators.kamaji.clastix.io` | Cluster | Extra kubeconfigs for selected tenants. The client name and groups are a fixed string, or a field copied off the TenantControlPlane |

The Cluster API control-plane provider is a second install. The Kind scripts install the Kamaji chart only. The provider adds two namespaced CRDs in `controlplane.cluster.x-k8s.io`. Current provider releases serve `v1alpha2` (since provider v0.20.0, June 2026). The example further down follows the published Cluster API guide, which still shows `v1alpha1`.

| Kind | CRD | Scope | Role |
|---|---|---|---|
| `KamajiControlPlane` (`ktcp`) | `kamajicontrolplanes.controlplane.cluster.x-k8s.io` | Namespace | The same control plane, as a Cluster API control-plane object |
| `KamajiControlPlaneTemplate` (`ktcpt`) | `kamajicontrolplanetemplates.controlplane.cluster.x-k8s.io` | Namespace | A template Cluster API uses to stamp `KamajiControlPlane` objects |

Field-level reference: [API reference](https://kamaji.clastix.io/reference/api/).

The admin kubeconfig for a tenant is a Secret named in `.status.kubeconfig.admin.secretName` (the `KUBECONFIG` column of `kubectl get tcp`). This repo reads `admin.conf` out of that Secret.

A second manager process is started per tenant (called a soot manager in the code) to reconcile that tenant's addons and kubeadm objects. The main manager reconciles the management-cluster objects: Deployments, Secrets, Services.

## What is inside a tenant pod

One replica is one pod with:

- `kube-apiserver`
- `kube-scheduler`
- `kube-controller-manager`
- `konnectivity-server` (on by default, port 8132)

Replicas are a normal Deployment. The Kind lab uses 1 so a single node can schedule it. The upstream sample uses 2. More replicas are how you get a highly available API, the same way you would run more API server pods. They still share the datastore you assigned.

The API is a Service. `LoadBalancer` is the default (MetalLB supplies the address in this lab). `NodePort` and `ClusterIP` work when a load balancer is the wrong tool. The default port is 6443 (`spec.networkProfile.port`).

## Datastore

The chart installs `kamaji-etcd`: a 3-member etcd StatefulSet in `kamaji-system`, registered as a `DataStore` named `default`. Tenants that omit `spec.dataStore` use that default. Keys for each tenant are isolated by prefix and by certificates. etcd 3.4+ namespaces are the mechanism; think of them as a schema, enforced with client certs.

That default is a shared etcd. One hundred control planes do not mean one hundred etcd clusters. The [datastore page](https://kamaji.clastix.io/concepts/datastore/) says the control plane is decoupled from the store: many tenants on one datastore, or a datastore per tenant when you want that.

On a shared etcd, compaction is etcd's job. Kamaji runs those API servers with `--etcd-compaction-interval=0`. Since Kubernetes v1.34 the API server serves paginated lists from its cache and only learns about compaction when it compacts etcd itself, so leaving the interval at zero keeps continue tokens from expiring. etcd's own `--auto-compaction-retention` can stay on.

`spec.exclusive: true` on an etcd `DataStore` pins it to one TenantControlPlane. Kamaji then gives that tenant's etcd user the `root` role and stops forcing the compaction interval off, so the API server compacts on the usual five-minute timer unless you set `--etcd-compaction-interval`. A second tenant pointed at that DataStore does not reconcile. `exclusive` is immutable. Moving a tenant onto an exclusive store is a live migration.

A pool is several DataStores you assign by hand. The datastore page describes a scheduler that would place a new tenant on a pool member. That scheduler is roadmap, not something you can turn on.

Other drivers:

| Driver | Notes |
|---|---|
| etcd | Default. One shared cluster, a pool of DataStores, or `exclusive: true` for a single tenant |
| MySQL, PostgreSQL | Through [kine](https://github.com/k3s-io/kine). Shared database, or one database per control plane |
| NATS | Experimental. Exactly one TenantControlPlane per datastore. A second tenant pointed at it will not reconcile |

The bundled etcd is a lab and bootstrap convenience. The chart README says an externally managed etcd is the production choice. Rackspace runs one MySQL database per control plane so a noisy tenant does not share a process with the others.

You can move a tenant between datastores of the **same driver** by changing the reference. Kamaji puts the API read-only, status goes `Ready` → `Migrating` → `Ready`, and you restart kubelets afterwards. Leftover data on the source is removed by you. The default migration timeout is five minutes.

## Konnectivity

Workers often cannot be dialed by the control plane (NAT, another VPC, a firewall, another cloud). Konnectivity reverses that. The server sidecar sits in the control-plane pod. An agent on the workers opens an outbound connection. `exec`, logs, port-forward, and metrics go through that tunnel.

The agent is a DaemonSet by default, or a Deployment with a replica count when you want a smaller footprint. Kamaji picks a Konnectivity version that matches the API server. For a very new Kubernetes release the matching image may not be published yet; you can pin an older agent because a version skew is allowed.

Leave it on unless the workers and the API share a network where direct dialing is the design.

## Cluster API

Two layouts, from the [Cluster API page](https://kamaji.clastix.io/cluster-api/):

1. **Standalone.** This lab. Join workers later with kubeadm or any script. [yaki](https://github.com/clastix/yaki) is one joiner.
2. **Control-plane provider.** A `KamajiControlPlane` plus an infrastructure provider. The machines are workers. There is no control-plane VM.

The install, the object shape, and the provider list are in [Cluster API](capi.md). NKP uses Cluster API too, with kubeadm control planes rather than Kamaji. That split is in [NKP](nkp.md). The picture of both is in [At a glance](map.md).

The management cluster and the worker machines do not have to be on the same cloud.

## Certificates and the tenant boundary

Kamaji rotates the API server, kubelet client, datastore client, front-proxy, and Konnectivity certificates, plus the client certs inside the admin, controller-manager, scheduler, and Konnectivity kubeconfigs. kubeadm's one-year lifetime applies. Rotation runs the day before expiry unless you change the deadline. The CA lasts ten years and rotates only when you annotate it, because every component and every node must restart and pick up the new CA.

For MySQL, PostgreSQL, and NATS, datastore PKI is external. Kamaji deletes the referenced Secret to ask for a new one.

Nothing in a tenant kubeconfig points at the management cluster. Deleting the TenantControlPlane deletes that tenant's control plane. It does not delete other tenants.
