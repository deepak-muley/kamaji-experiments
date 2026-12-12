# Kamaji experiments

A local lab and a short field guide for [Kamaji](https://kamaji.clastix.io/), the Kubernetes operator that runs many tenant control planes as pods inside one management cluster.

Kind is for learning. Kamaji's own Kind guide says the same thing: production belongs on a real cluster. This repo follows that guide and wraps it in scripts so you can create a tenant API, point `kubectl` at it, and see that a second tenant is a different API.

## Quick start

You need Docker, [`kind`](https://kind.sigs.k8s.io/), Helm, `kubectl`, `jq`, and `curl`. On a Mac, give Docker Desktop at least 8 GB of memory. The first run pulls cert-manager, MetalLB, Kamaji, a 3-member etcd, and a Kubernetes control-plane image. Expect several minutes, longer on a cold cache.

```bash
./scripts/up.sh
./scripts/tenant-kubectl.sh version
./scripts/tenant-kubectl.sh get nodes
./scripts/down.sh
```

`make play` is the same path plus a status dump and a `readyz` check. `make isolation` creates a second tenant and checks that a namespace on the first API is invisible to the second.

The management kubeconfig is written to `.kube/management.kubeconfig` and is gitignored. It does not replace `~/.kube/config`.

```bash
export KUBECONFIG="$PWD/.kube/management.kubeconfig"
kubectl get tcp -A
```

## Scripts

| Command | What it does |
|---|---|
| `./scripts/up.sh` | Kind cluster, cert-manager, MetalLB, Kamaji, and tenant `demo` |
| `SKIP_TENANT=1 ./scripts/up.sh` | Stop before any TenantControlPlane |
| `./scripts/tenant-create.sh payments` | Another tenant. `TCP_REPLICAS` and `KUBERNETES_VERSION` override the manifest |
| `./scripts/tenant-kubectl.sh [--tcp NAME] …` | `kubectl` for that tenant. On Docker Desktop this runs inside the Kind node |
| `./scripts/tenant-shell.sh [NAME]` | Shell on the Kind node with the tenant kubeconfig loaded |
| `./scripts/tenant-kubeconfig.sh [NAME]` | Print the path of the admin kubeconfig under `.kube/tenants/` |
| `./scripts/tenant-delete.sh NAME` | Delete one control plane and its local kubeconfig |
| `./scripts/status.sh` | CRDs, DataStores, TenantControlPlanes, pods |
| `./scripts/logs.sh [--tcp NAME]` | Kamaji controller logs, or that tenant's control-plane pod |
| `./scripts/test-isolation.sh` | Two APIs, one namespace, `NotFound` on the other side |
| `./scripts/play.sh` | `up`, status, `version`, `get nodes`, `readyz` |
| `./scripts/down.sh` | Delete the Kind cluster named `kamaji` and `.kube/` |

`make up`, `make down`, `make status`, `make play`, `make isolation`, and `make tenant NAME=payments` call the same scripts.

Re-running `up` reuses the Kind cluster and Helm releases.

## What you are looking at

Kamaji turns one Kubernetes cluster (the **management cluster**) into a place that hosts many independent control planes. Each **TenantControlPlane** is a Deployment of upstream `kube-apiserver`, `kube-scheduler`, and `kube-controller-manager`, plus a Konnectivity sidecar. State goes to a **DataStore** (etcd by default; MySQL or PostgreSQL through kine). Worker machines belong to the tenant and join that API. They are not the management cluster's nodes.

In this lab the tenant has no workers. `kubectl get nodes` is empty on purpose. `version` and `readyz` are the checks that the API is real.

## Read next

Start with the pictures if the rest is more than you want in one sitting.

| Doc | Contents |
|---|---|
| [At a glance](docs/map.md) | Diagrams for the whole guide |
| [Cluster API](docs/capi.md) | Kamaji as the control plane, infrastructure providers for workers |
| [NKP](docs/nkp.md) | Nutanix Kubernetes Platform next to Kamaji, including 100 managed clusters |
| [When to use it](docs/when-to-use.md) | Kamaji, Capsule, vCluster, Cluster API, hyperscalers |
| [Architecture](docs/architecture.md) | 100 separate clusters on one management cluster, shared etcd, the full CRD list |
| [Kind lab](docs/kind-lab.md) | What the scripts install, macOS networking, troubleshooting |
| [Operations](docs/operations.md) | Upgrades, certificates, backup, GitOps, release channels |
| [Managed Kubernetes](docs/managed-kubernetes.md) | How a Kubernetes-as-a-service is shaped, and who runs it |
| [Scale](docs/scalability.md) | One shared etcd for 100 control planes, and how you split it |
| [References](docs/references.md) | Docs, talks, posts |

Versions pinned by the scripts match the [Kind guide](https://kamaji.clastix.io/getting-started/kamaji-kind/) as checked for this repo: cert-manager `v1.18.3`, MetalLB `v0.15.3`, Kamaji chart `0.0.0+latest`. The tenant manifest tracks the upstream sample (`v1.36.3`) with **1 replica** instead of 2, so a single Kind node can schedule it. Override with `KUBERNETES_VERSION` and `TCP_REPLICAS`.

`0.0.0+latest` is the floating lab channel. Since July 2024, semver-stable Kamaji images and charts are a Clastix subscription. Do not point a production cluster at this chart version.
