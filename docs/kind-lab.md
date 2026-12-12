# Kind lab

The scripts follow [Kamaji on Kind](https://kamaji.clastix.io/getting-started/kamaji-kind/). Kind is a learning cluster. Do not treat this kubeconfig as a production management plane.

## What `./scripts/up.sh` does

1. `kind create cluster --name kamaji`, kubeconfig at `.kube/management.kubeconfig`.
2. cert-manager `v1.18.3` (Kamaji's admission webhooks need the certificates).
3. MetalLB `v0.15.3`, then an `IPAddressPool` on the IPv4 Kind network: `<first-two-octets>.255.200-250`. The pool is derived from the `kind` Docker network so it matches the official guide, including the IPv6 case where a naive gateway string glues an IPv6 prefix onto the IPv4 range.
4. Helm release `kamaji` in `kamaji-system`, chart `0.0.0+latest`, with `resources=null` so the chart's limits do not squeeze a laptop node. The chart's etcd subchart installs `kamaji-etcd` and a `DataStore` named `default`.
5. Namespace `tenants` and TenantControlPlane `demo` from [`manifests/tenant-control-plane.yaml`](../manifests/tenant-control-plane.yaml).

Skip step 5 with `SKIP_TENANT=1`.

Pinned versions are the ones on the Kind guide when this repo was written. Override them:

| Variable | Default | Meaning |
|---|---|---|
| `KIND_CLUSTER_NAME` | `kamaji` | Kind cluster name. `down.sh` deletes this name only |
| `CERT_MANAGER_VERSION` | `v1.18.3` | Helm chart version |
| `METALLB_VERSION` | `v0.15.3` | Manifest tag |
| `KAMAJI_CHART_VERSION` | `0.0.0+latest` | Floating lab channel |
| `KAMAJI_IMAGE_TAG` | empty | Set to `latest` to match the generic install guide |
| `TCP_NAME` | `demo` | Default tenant |
| `TCP_NAMESPACE` | `tenants` | Namespace for TenantControlPlanes |
| `TCP_REPLICAS` | `1` | Upstream sample uses 2 |
| `KUBERNETES_VERSION` | `v1.36.3` | Must look like `v1.36.3` |
| `SKIP_TENANT` | `0` | `1` skips tenant creation |

## What "working" looks like

```bash
./scripts/status.sh
./scripts/tenant-kubectl.sh version
./scripts/tenant-kubectl.sh get --raw=/readyz
./scripts/tenant-kubectl.sh get nodes
```

- `status` shows Kamaji CRDs, a DataStore `default`, and `demo` in status `Ready`.
- `version` reports the tenant's Kubernetes version, which is the version on the TenantControlPlane, not the Kind node's version.
- `readyz` prints `ok`.
- `get nodes` prints an empty list. No worker has joined. That is the end of the upstream Kind guide as well.

On Docker Desktop the MetalLB address (often `172.19.255.200:6443`) is not routed to your Mac. `tenant-kubectl.sh` detects that and runs `kubectl` inside the `kamaji-control-plane` container, where the Kind network can reach MetalLB. `tenant-shell.sh` drops you in that container with `KUBECONFIG` already set.

On Linux, the MetalLB address is often reachable from the host. The script uses the local kubeconfig in that case.

The file from `tenant-kubeconfig.sh` is still a normal admin kubeconfig. If you export it on a Mac and `kubectl` times out, you are hitting the Docker bridge, not a broken control plane. Use `tenant-kubectl.sh`.

## A second tenant

```bash
./scripts/tenant-create.sh payments
./scripts/tenant-kubectl.sh --tcp payments get ns
./scripts/test-isolation.sh
./scripts/tenant-delete.sh payments
```

`test-isolation.sh` creates `demo-b`, creates namespace `isolation-demo` on `demo`, and expects `NotFound` from `demo-b`. It leaves `demo-b` running. A second control plane is another multi-container pod plus the same shared etcd. Delete it when you are done looking.

## Useful inspection

```bash
export KUBECONFIG="$PWD/.kube/management.kubeconfig"
kubectl get tcp -A
kubectl -n tenants describe tcp demo
kubectl -n kamaji-system get pods
kubectl get datastore
./scripts/logs.sh
./scripts/logs.sh --tcp demo
```

The tenant Deployment in namespace `tenants` is named after the TenantControlPlane. Its containers are the API server, scheduler, controller-manager, and Konnectivity server.

## Tear down

```bash
./scripts/down.sh
```

This deletes Kind cluster `kamaji` (or `KIND_CLUSTER_NAME`) and removes `.kube/`. It does not touch `~/.kube/config`.

## Troubleshooting

**MetalLB webhook rejects the pool with a garbage CIDR** that starts with `fc00:` and then an IPv4 address. The Kind network has IPv6 enabled and the gateway string was concatenated. `up.sh` selects the IPv4 gateway with `jq`. Check with:

```bash
docker network inspect kind | jq '.[0].EnableIPv6, .[0].IPAM.Config'
```

**`rollout status deploy/controller` fails in `metallb-system`.** The v0.15 native manifest names the Deployment `controller` and the DaemonSet `speaker`. If a newer manifest renames them, `kubectl -n metallb-system get deploy,ds` shows the new names. Fix the two `rollout status` lines in `scripts/up.sh`.

**etcd pods stay Pending.** The chart runs three etcd members. They are supposed to fit on one Kind node. If a required anti-affinity rule or a lack of memory leaves them Pending, `kubectl -n kamaji-system describe pod` shows why. Raise Docker Desktop memory. This lab wants about 8 GB for the VM.

**Tenant stays below `Ready` for a long time.** The first control plane pulls `kube-apiserver`, `kube-controller-manager`, `kube-scheduler`, CoreDNS, kube-proxy, and Konnectivity. `tenant-create.sh` waits up to 15 minutes and then describes the TCP. `ImagePullBackOff` on the version in the manifest means that tag is not published. Recreate with a version that exists:

```bash
KUBERNETES_VERSION=v1.33.4 ./scripts/tenant-create.sh demo
```

The script only accepts `vMAJOR.MINOR.PATCH`.

**Helm repo add says the repo already exists.** `up.sh` treats that as success and continues. A second `./scripts/up.sh` is the intended way to resume after a partial failure.

**`0.0.0+latest` moved and the install breaks.** That chart tracks main. Pin whatever the Kind guide currently shows, or set `KAMAJI_CHART_VERSION` and, if the guide says so, `KAMAJI_IMAGE_TAG=latest`.

**Admission webhook errors on the TCP.** cert-manager must be Ready before Kamaji. `up.sh` installs it with `--wait`. If you interrupted the script, run it again.

**Worker nodes.** This lab does not join any. A real worker needs the tenant's join information and a route to the API endpoint (or Konnectivity outbound). Cluster API or kubeadm does that on a real machine. Kind-in-Kind joins are possible and are outside this repo on purpose, because the official exercise stops at an empty node list.
