# Managed Kubernetes

A managed Kubernetes service, in the sense EKS or GKE mean it, is: the provider runs the control plane, the customer gets an API endpoint and a kubeconfig, and worker nodes are the capacity the customer (or the provider) attaches. The customer does not SSH to etcd.

Kamaji is that split, as an operator you run. The management cluster is the provider's platform. Each `TenantControlPlane` is a customer's control plane. Worker VMs, bare metal, or edge boxes join only that customer's API. They can sit in another region or another cloud because Konnectivity is an outbound tunnel from the worker to the control plane.

The management cluster is the availability domain for every tenant API. Run it like a platform: multiple nodes, a datastore you can restore, upgrades you have rehearsed, and a network path from every worker fleet to the API Service.

## A concrete layout

1. One or a few highly available management clusters. Platform engineers use these. Tenants never receive their kubeconfig.
2. A datastore plan. Start with one external etcd (or the chart's etcd only in a lab). Split into a pool of DataStores when one process is too much blast radius. Or give each tenant a database, which is what Rackspace does with MySQL.
3. A way to create machines. Cluster API when an infrastructure provider exists (vSphere, Proxmox, OpenStack, public cloud, KubeVirt, bare metal). Terraform or Ansible when it does not. vCloud in the TINEXT story is the second kind.
4. GitOps on the management cluster that installs CNI, CSI, and policy into each tenant using that tenant's admin kubeconfig.
5. Konnectivity left enabled so workers can live on the customer's network.
6. Backups split the way [operations](operations.md) describes: object backup for the TenantControlPlane, native backup for the datastore.
7. An address plan. One LoadBalancer per tenant does not survive hundreds of clusters on a small IPv4 range. Decide on NodePort, a shared ingress, or a real load-balancer pool before the fleet is large.

Provisioning time is a property of image cache, datastore latency, and how many control planes you create at once. The published benchmark reconciled 100 control planes in about 7.5 minutes against one etcd. Adopters quote single control planes in seconds once the platform is warm. See [scale](scalability.md).

## Who runs it this way

These are public write-ups, not a claim that every detail of their internal platform matches the lab in this repo.

**OVHcloud Managed Kubernetes Service Standard.** OVHcloud's own material and a CNCF case study describe an open-source stack that includes Kamaji, Cluster API, Cilium, and Argo CD. Jérémie Monsinjon, Head of Containers at OVHcloud, is quoted on the Kamaji site: it is simple, efficient, and scalable.

**Rackspace Spot.** Spot instances made a 3-VM control plane the wrong cost and the wrong latency. Rackspace's [November 2025 post](https://blog.rackspacecloud.com/blog/2025/11/24/a_new_paradigm_for_cloud-native_infrastructure/) describes Kamaji hosting each control plane as pods in a shared management cluster, isolated with namespaces, RBAC, and network segmentation. Cluster API drives lifecycle through `KamajiControlPlane`. They use one MySQL database per control plane. Workers can be in other regions or clouds and connect outbound with Konnectivity. They report control planes in seconds and hundreds of them on shared infrastructure. [Clastix's story](https://clastix.io/success-stories/rackspace/) matches that account. Kevin Carter, Director at Rackspace, is quoted saying they run Kamaji in Spot and the results are impressive.

**TINEXT Cloud.** Swiss sovereign Kubernetes-as-a-service, about 350 customers, two Kamaji management clusters. vCloud has no Cluster API, so workers are provisioned with Terraform. The point of the design is data residency and a control plane that is not a per-cluster VM tax. [Story](https://clastix.io/success-stories/how-tinext-cloud-built-swiss-sovereign-kubernetes-with-no-control-plane-tax-for-350-customers/).

**Dinova (Maggioli).** A managed service for a cloud provider. Kamaji for control planes, [Sveltos](https://projectsveltos.github.io/sveltos/) for addon install and drift repair. Worker nodes were on a separate hypervisor and a cluster took 1–2 days. kMetal, built on Kamaji, runs tenant workloads on KVM on the servers they already had. They report provisioning in minutes and control planes in under 16 seconds. [Story](https://clastix.io/success-stories/how-dinova-built-a-scalable-and-resilient-managed-kubernetes-service/).

**Datacomm.** A CNCF-conformant managed Kubernetes service on hosted control planes. [Story](https://clastix.io/success-stories/datacomm/).

**NVIDIA.** The DOCA Platform Framework uses Kamaji to provision control planes for BlueField DPU clusters. That is NVIDIA's product documentation, not a Clastix blog.

**Cozystack.** A CNCF Sandbox platform built on Kamaji.

The project's adopters list also names Mistral AI, Platform9, Aruba Cloud, Namecheap, UNICC, Sovereign Cloud Stack, Netsons, and WOBCOM. Orange, TIM, and IONOS have been listed under research and development. Treat the list as "these organisations have been named publicly", and read the primary source before you repeat a metric.

## What the customer receives

An API endpoint, an admin kubeconfig, and machines that show up as nodes. They can install CRDs, admission webhooks, and their own CNI plugins. They do not get a shell on the management cluster, and their API server process is a pod they do not schedule.

What they do not receive from Kamaji itself: worker image builds, CNI, CSI, ingress, backup of their etcd, or a UI. Those are the rest of the product. The Kamaji Console is a Clastix component on top of the open-source operator.
