#!/usr/bin/env bash
# Apply a TenantControlPlane and wait until its status is Ready.
#
#   ./scripts/tenant-create.sh              # name: demo
#   ./scripts/tenant-create.sh payments
#   TCP_REPLICAS=2 KUBERNETES_VERSION=v1.36.3 ./scripts/tenant-create.sh payments

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require_cmd kubectl
ensure_mgmt_kubeconfig

name="${1:-${TCP_NAME}}"
ns="${TCP_NAMESPACE}"
rendered="${ROOT}/.kube/rendered/${ns}-${name}.yaml"

render_tenant_manifest "${name}" "${ns}" "${TCP_REPLICAS}" "${KUBERNETES_VERSION}" "${rendered}"

log "ensuring namespace ${ns}"
mgmt create namespace "${ns}" --dry-run=client -o yaml | mgmt apply -f -

log "applying TenantControlPlane ${ns}/${name} (kubernetes ${KUBERNETES_VERSION}, replicas ${TCP_REPLICAS})"
mgmt apply -f "${rendered}"
wait_for_tcp "${name}" "${ns}"

kubeconfig="$(write_tenant_kubeconfig "${name}" "${ns}")"
log "admin kubeconfig written to ${kubeconfig}"
log "use it with: ./scripts/tenant-kubectl.sh --tcp ${name} get nodes"
