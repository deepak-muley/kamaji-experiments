# Operations

This is the production-shaped picture. The Kind scripts are the small version of steps 1–4.

## Bring up a management cluster

1. Run a real Kubernetes cluster. This is the management cluster. Size it for the Kamaji controller, the datastores, and one pod (or more) per tenant control plane.
2. Install cert-manager. Kamaji's validating and mutating webhooks are TLS, and those certificates come from cert-manager.
3. Provide storage. The Kind cluster already has a local-path provisioner. A real cluster needs a CSI driver if you use the bundled etcd, or you point Kamaji at an etcd or database you run yourself.
4. Install Kamaji from the Clastix chart. For GitOps, install the CRD chart and the operator chart separately so Flux or Argo CD can own the CRDs.

```bash
helm repo add clastix https://clastix.github.io/charts
helm upgrade --install kamaji clastix/kamaji \
  --namespace kamaji-system \
  --create-namespace \
  --version 0.0.0+latest \
  --set image.tag=latest
```

That `0.0.0+latest` line is what the generic guide publishes for the open-source edge channel. Read [Release channels](#release-channels) before you use it outside a lab. The Kind script adds `--set resources=null` because the guide does that for Kind. Leave the chart's requests and limits in place on a real cluster.

5. Create a `TenantControlPlane` (or a `KamajiControlPlane` if Cluster API owns the machines).
6. Give the tenant a kubeconfig from the admin Secret. Join workers with kubeadm or Cluster API. Install a CNI on the tenant. Kamaji does not pick one.

Expose the API with a load balancer, NodePort, or ClusterIP. One load balancer per tenant is the default and spends an address per cluster. An ingress in front of many APIs is an enterprise addon (HAProxy Kubernetes Ingress is the one Clastix documents).

## Upgrade a tenant

Patch `spec.kubernetes.version` on the TenantControlPlane, or on the KamajiControlPlane when Cluster API is in front. Stay inside the Kubernetes version skew policy.

Default strategy is blue/green: new control-plane pods come up, then the old ones go away. That is fast, and it briefly needs twice the pods and a burst of datastore connections. Set a rolling strategy when the management cluster or the datastore cannot take that burst.

Kamaji does not upgrade worker nodes. kubeadm or Cluster API does.

## Certificates

Rotated automatically, by default the day before the one-year kubeadm expiry: API server, API server kubelet client, datastore client, front-proxy, Konnectivity, and the client certificates in the admin, controller-manager, scheduler, and Konnectivity kubeconfigs. You can move the deadline (a week ahead, for example) or force rotation by annotating Secrets.

The CA is ten years and is manual. Annotating it rolls the CA, restarts control-plane components, and requires every node to pick up the new CA and node certificates. That is why it is not on the automatic timer.

MySQL, PostgreSQL, and NATS certificates are not minted by Kamaji. The controller deletes the Secret; your PKI has to put a new one back.

## Backup

Two different things:

- **The TenantControlPlane and its Secrets.** Velero, or any namespace backup, can restore the object. The control plane goes `NotReady` and then `Ready` as pods come back. This does not restore etcd or SQL data.
- **The datastore.** Use etcd snapshot or the database's backup. If the datastore is gone, restore it first, then the Kubernetes objects. Kamaji does not ship a datastore backup.

## GitOps

The CRD chart can be released on its own so an app-of-apps does not fight the operator chart over CRDs. A pattern Clastix documents is Flux on the management cluster, aimed at each tenant's admin kubeconfig Secret, so addons reconcile into tenants without installing Flux in every tenant.

## Observability

The controller exposes Prometheus metrics: tenant and datastore counts, certificate status, reconcile timings, build info, plus the usual controller-runtime series. A Grafana dashboard ships in the Kamaji repo. Tenant components can be scraped on the API server, controller-manager, and scheduler ports.

The metrics port is plaintext and unauthenticated unless you turn on secure serving or block it with a NetworkPolicy. Treat that as a lab default.

Telemetry is on by default. It sends the Kamaji version, the Kubernetes version, tenant versions, control-plane counts by status, and a UUID to a Clastix endpoint. Clastix says it does not collect personal data. Disable it with a Helm value or a controller flag when policy says so.

## Release channels

| Channel | What it is |
|---|---|
| `latest` | Every commit on main. The Kind guide uses chart `0.0.0+latest`. Fine for this repo. |
| `edge` | Monthly open-source builds, versioned by year-month. The channel to pin if you run open source and want something quieter than main. |
| Stable semver | Not published as open source since July 2024. Subscription images and charts from Clastix. |

Confirm supported management-cluster and tenant Kubernetes versions against current release notes. The docs matrix has lagged release notes before.

## Commercial add-ons

Clastix sells support and a console (list of tenant control planes, plus enterprise pieces for infrastructure drivers, delivery, auth, audit, metrics, and backup). The ingress addon above is one of those closed components. The operator, the Cluster API provider, and kamaji-etcd are Apache 2.0.
