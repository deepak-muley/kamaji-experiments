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

Other drivers:

| Driver | Notes |
|---|---|
| etcd | Default. One shared cluster, or a pool of DataStores |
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
