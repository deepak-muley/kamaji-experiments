# Scale

Kamaji does not publish a maximum number of tenant control planes. The limit is the management cluster (CPU, memory, pods, Services) and how you split datastores. A shared etcd is operationally smaller and couples every tenant to one failure domain. A datastore per tenant costs more and isolates noisy neighbors.

## One management cluster, one hundred APIs

The hundred are separate clusters. [Architecture](architecture.md) draws that. What they share is the management cluster's nodes, and, in the default install, one etcd.

The control-plane pods are the part that scales by adding nodes. In the benchmark below, 100 tenants at 2 replicas each sat on 25 `r3.xlarge` nodes. Kamaji itself and the datastore sat on 2 `t3.medium` nodes. Each new tenant is another Deployment and another Service, not another etcd member.

etcd scales differently. It stays one cluster until you add a DataStore. Every tenant is a key prefix and a client certificate inside that cluster. The published proof that this holds 100 is the run below, all on one etcd. That is not a claim that the same etcd holds 500. etcd's ceiling is the usual one: disk, memory, fsync latency, and request rate, plus one failure domain for every tenant on it. Compaction on a shared store is described in [Architecture](architecture.md).

Three ways past a single etcd, from the [datastore page](https://kamaji.clastix.io/concepts/datastore/):

| Layout | What you run | When it fits |
|---|---|---|
| One shared etcd | The default `DataStore`. The 100-tenant benchmark. | The fleet is small enough that one etcd's disk and one failure domain are acceptable. |
| A pool of DataStores | Several etcd clusters, or several databases. You set `spec.dataStore` on each tenant. | One process is too much blast radius or too much request rate. Assignment is manual. Automatic placement is on the roadmap, not shipped. |
| One store per tenant | etcd with `spec.exclusive: true`, or one MySQL or PostgreSQL database per control plane. Rackspace does the database version. | A noisy tenant must not share a process with the others. Costs a datastore per cluster. |

A second tenant pointed at an exclusive etcd DataStore does not reconcile. SQL through kine can be shared or one database per control plane. NATS is experimental and is already one TenantControlPlane per datastore.

## Published benchmark

Source: [Benchmark](https://kamaji.clastix.io/reference/benchmark/) and the [FAQ](https://clastix.io/faq/kamaji/). This is the number to cite. Other figures in slides should be traced back to a write-up before you repeat them.

The reference run created **100** TenantControlPlanes on an **EKS** management cluster, all on **one etcd** DataStore.

| Item | Value |
|---|---|
| Time to Ready for all 100 | about 7 minutes 30 seconds |
| Pace | about one control plane every 4.5 seconds, averaged across that run |
| Infra node pool | 2× `t3.medium` (Kamaji, monitoring, datastore) |
| Workload node pool | 25× `r3.xlarge` (the control-plane pods) |
| Each tenant | 2 replicas, API server request 100m CPU and 320Mi memory, Kubernetes v1.25.4, Service type `ClusterIP` |
| Kamaji memory | peaked around 600 MiB |
| Kamaji CPU | fluctuated during certificate generation |

Kamaji was installed with `resources=null` for that run so the process could use the node. A larger benchmark with multiple datastores is described as future work.

Clastix later described that same run as roughly 12m CPU and 6 MiB of controller memory per control plane, averaged. That is their reading of this benchmark, in [Setting the Record Straight on Kamaji](https://clastix.io/post/setting-the-record-straight-on-kamaji/) (October 2026), not a second experiment. The FAQ's note still applies: marketing numbers that are not this benchmark should be attributed, not treated as a spec sheet.

## What operators have said in public

- Rackspace: a management cluster hosts **hundreds** of control planes. Their own post is linked from [Managed Kubernetes](managed-kubernetes.md).
- Clastix FAQ: adopter deployments **in the range of 500 or more** clusters on premises.
- The docs describe the design target as hundreds or thousands. That is a design statement, not a test report.

There is no published run of 500 or 1,000 control planes with the same method section as the 100-tenant benchmark. Plan capacity from the benchmark, then from your datastore and node-pool measurements.

## How the controller scales

One manager reconciles management-cluster objects. Each TenantControlPlane then gets its own manager for addons and kubeadm resources. Certificate work is a visible CPU spike in the 100-tenant run, which matches a loop that creates many control planes at once. Pace a fleet-wide upgrade. A for-loop that applies 100 version bumps at the same moment is the same shape as that benchmark, and the datastore sees all of it.

Blue/green upgrades double control-plane pods for a short time. At fleet scale that is a capacity plan, not a default you ignore.

## What to measure if you repeat it

- Time from `kubectl apply` to `status` Ready.
- Kamaji process CPU and memory, and etcd (or SQL) latency and disk.
- Management-cluster pod count, Service count, and address usage.
- Restore time for one datastore and for one tenant namespace.

The Kind lab in this repo is not a scale test. One Kind node and the bundled 3-member etcd will fall over long before the EKS layout above.
