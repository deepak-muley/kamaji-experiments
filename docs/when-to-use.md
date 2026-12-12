# When to use Kamaji

Kamaji is for people who need **many real Kubernetes clusters**, each with its own API server, its own version, and cluster-admin for the tenant. The cost it removes is the dedicated control-plane machines: three VMs (or a hosted control plane you do not operate) per cluster.

Use it when that sentence describes the job. The projects below solve different jobs.

## Choose by the isolation you actually need

| You need | Use |
|---|---|
| Many clusters, each tenant is cluster-admin, each cluster can run its own Kubernetes version | Kamaji |
| One shared cluster, tenants separated by namespace, no cluster-admin | [Capsule](https://projectcapsule.dev/) |
| Virtual clusters whose pods still run on the same worker nodes | vCluster |
| Machines and lifecycle already expressed as Cluster API, and you want the control plane hosted as pods | Kamaji as the Cluster API control-plane provider |
| A control plane someone else operates and you only manage workers | EKS, GKE, AKS, or another hyperscaler managed service |
| A full Kubernetes-as-a-service product in one project, including garden, seed, and shoot | Gardener |
| Hosted control planes that must be OpenShift, or must be k0s | HyperShift, or k0smotron |

Capsule and Kamaji come from the same company and are meant to sit next to each other. Capsule is the CNCF Sandbox project. Kamaji is Apache 2.0, produces clusters you can conformance-test, and is not itself a CNCF project.

Cluster API does not replace Kamaji. Cluster API provisions infrastructure and joins machines. Kamaji (or kubeadm, or another control-plane provider) is what those machines talk to. You can run Kamaji alone and join nodes with kubeadm, Ansible, or Terraform. You add Cluster API when you want the machines to be declarative too.

## Shapes that fit

These are the use cases Kamaji documents:

- **Kubernetes as a service.** A platform team or a cloud provider hands each customer a cluster. The management cluster is yours. The worker VMs or bare metal are the customer's, or you provision them and they still join only their API.
- **Private cloud / platform engineering.** Business units get a real cluster and a real admin kubeconfig, with a shared fleet of control planes behind them.
- **Bare metal.** Control planes share a small management cluster so the physical servers can be workers instead of etcd members.
- **Edge.** Control planes stay in a central cluster. Edge boxes are workers and dial out through Konnectivity. The edge site does not run etcd.
- **Mixed infrastructure.** The management cluster can live on a different cloud from the workers, as long as workers can reach the API (directly, or outbound via Konnectivity).

## Shapes that fit something else

- Tenants only need a namespace, quotas, and a few RBAC rules. Capsule (or plain namespaces) is the smaller system.
- You want density by sharing worker nodes across tenants. That is a virtual-cluster design. Kamaji workers are dedicated to one tenant.
- You have a handful of clusters and the three control-plane VMs are already cheap and well automated. Hosting them as pods adds a management cluster you now have to run well, because every tenant API depends on it.
- You want the hyperscaler to own upgrades, etcd, and the API SLA. Kamaji is the pattern those products use, implemented so you run it.

## What "a tenant cluster" includes

Kamaji owns the control plane: bootstrap, replicas, version, certificates, the Service in front of the API, CoreDNS, kube-proxy, and Konnectivity when you enable those addons.

It does not own worker upgrades, the CNI, or the CSI. Workers move with kubeadm or with Cluster API. Datastore backup is the backup tool for etcd or for the SQL database you chose. Velero can restore the TenantControlPlane object and its Secrets; it does not restore the datastore contents.

A tenant cannot see the management cluster, and tenants cannot see each other. That is a design rule (one-way management), and `./scripts/test-isolation.sh` checks the API half of it in this lab.
