# References

Primary docs first. Talks and adopter posts after that. Versions and limits in this repo were checked against these pages.

## Project

- [Kamaji documentation](https://kamaji.clastix.io/)
- [Kind guide](https://kamaji.clastix.io/getting-started/kamaji-kind/) — what `scripts/up.sh` automates
- [Generic install](https://kamaji.clastix.io/getting-started/kamaji-generic/)
- [Tenant control plane](https://kamaji.clastix.io/concepts/tenant-control-plane/)
- [Datastore](https://kamaji.clastix.io/concepts/datastore/)
- [Konnectivity](https://kamaji.clastix.io/concepts/konnectivity/)
- [Datastore migration](https://kamaji.clastix.io/guides/datastore-migration/)
- [Alternative datastores](https://kamaji.clastix.io/guides/alternative-datastore/)
- [Cluster API](https://kamaji.clastix.io/cluster-api/)
- [KamajiControlPlane provider](https://kamaji.clastix.io/cluster-api/control-plane-provider/)
- [Infrastructure providers on the docs site](https://kamaji.clastix.io/cluster-api/other-providers/)
- [cluster-api-control-plane-provider-kamaji](https://github.com/clastix/cluster-api-control-plane-provider-kamaji) — version pins and per-provider notes, including [Nutanix](https://github.com/clastix/cluster-api-control-plane-provider-kamaji/blob/master/docs/providers-nutanix.md)
- [Provider v0.20.0](https://github.com/clastix/cluster-api-control-plane-provider-kamaji/releases/tag/v0.20.0) — CAPI v1beta2 contract, `KamajiControlPlane` `v1alpha2`
- [Benchmark](https://kamaji.clastix.io/reference/benchmark/)
- [API reference](https://kamaji.clastix.io/reference/api/)
- [GitHub](https://github.com/clastix/kamaji)
- [Helm charts](https://clastix.github.io/charts)
- [Sample TenantControlPlane](https://github.com/clastix/kamaji/blob/master/config/samples/kamaji_v1alpha1_tenantcontrolplane.yaml)
- [FAQ](https://clastix.io/faq/kamaji/) — release channels, telemetry, adopters, scale wording
- [yaki](https://github.com/clastix/yaki) — a small node joiner for standalone Kamaji

## NKP

Pages used for [NKP](nkp.md).

Public pages for Path B (CAPX workers, Kamaji control plane). The cluster-type list is on the portal.

- [Kamaji and Nutanix](https://github.com/clastix/cluster-api-control-plane-provider-kamaji/blob/master/docs/providers-nutanix.md) — `NutanixCluster`, `KamajiControlPlane`, worker machines, endpoint, CCM `nodeSelector`
- [CAPX getting started](https://opendocs.nutanix.com/capx/latest/getting_started/) — public CAPX install. `clusterctl init -i nutanix`. This flow still creates control-plane machines.
- [cluster-api-provider-nutanix](https://github.com/nutanix-cloud-native/cluster-api-provider-nutanix)
- [clusterctl init](https://cluster-api.sigs.k8s.io/reference/clusterctl/commands/init) — `--control-plane` skips the automatic kubeadm control-plane provider

Portal pages. They sit behind a Nutanix login.

- [Cluster types, NKP 2.19](https://portal.nutanix.com/page/documents/details?targetId=Nutanix-Kubernetes-Platform-v2_19:top-nkp-cluster-types-c.html)
- [Concepts, NKP 2.18](https://portal.nutanix.com/page/documents/details?targetId=Nutanix-Kubernetes-Platform-v2_18:top-nkp-concepts-terms-c.html) — Konvoy, Kommander, Image Builder, CNI per provider
- [CAPI concepts, NKP 2.19](https://portal.nutanix.com/page/documents/details?targetId=Nutanix-Kubernetes-Platform-v2_19:top-nkp-capi-concepts-c.html)
- [Infrastructure providers, NKP 2.18](https://portal.nutanix.com/page/documents/details?targetId=Nutanix-Kubernetes-Platform-v2_18:top-infrastructure-providers-c.html)

## Comparisons and design notes

- [Kamaji vs vCluster](https://clastix.io/post/kamaji-vs-vcluster/)
- [Setting the Record Straight on Kamaji](https://clastix.io/post/setting-the-record-straight-on-kamaji/) (October 2026) — datastore defaults and how to read the benchmark
- [Hosted control planes, v0.6](https://clastix.io/post/kamaji-sets-a-new-standard-for-hosted-control-planes-architectures/)
- [What the pod-based control plane costs](https://bex.co/blog/2026/09/09/kamaji-tenant-control-planes-as-pods) — independent write-up of the same benchmark
- [Capsule](https://projectcapsule.dev/) — namespace multi-tenancy, the other Clastix project

## Adopters, in their own words where possible

- [Rackspace, control planes as workloads](https://blog.rackspacecloud.com/blog/2025/11/24/a_new_paradigm_for_cloud-native_infrastructure/)
- [Rackspace story on Clastix](https://clastix.io/success-stories/rackspace/)
- [TINEXT Cloud](https://clastix.io/success-stories/how-tinext-cloud-built-swiss-sovereign-kubernetes-with-no-control-plane-tax-for-350-customers/)
- [Dinova](https://clastix.io/success-stories/how-dinova-built-a-scalable-and-resilient-managed-kubernetes-service/)
- [Datacomm](https://clastix.io/success-stories/datacomm/)

## Talks

- [Hands-on introduction, Rawkode Live](https://www.youtube.com/watch?v=HhevxwQWQ88) — best first video
- [KubeCon EU 2024, hosted control planes panel](https://www.hallway.video/watch/j3ARknQ6PoM) — Apple, IBM, Red Hat, Mirantis, Clastix
- [May the Control Plane be with you, Voxxed Days Ticino 2026](https://youtu.be/tzmEudUS9Os)
- [Scale-out and scale to zero](https://www.youtube.com/watch?v=57SabgFSB78)

The Kind guide page also embeds a video of the Kind install. Prefer that page's video if it disagrees with an older talk, because the talks predate later chart defaults.
