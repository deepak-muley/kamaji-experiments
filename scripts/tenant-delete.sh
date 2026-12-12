#!/usr/bin/env bash
# Delete one TenantControlPlane. The Kind cluster keeps running.
#
#   ./scripts/tenant-delete.sh payments

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require_cmd kubectl
ensure_mgmt_kubeconfig

name="${1:-}"
[[ -n "${name}" ]] || die "usage: ./scripts/tenant-delete.sh <tenant-name>"
valid_dns_label "${name}" || die "tenant name '${name}' must be a DNS label"

log "deleting TenantControlPlane ${TCP_NAMESPACE}/${name}"
mgmt -n "${TCP_NAMESPACE}" delete tenantcontrolplane "${name}" --wait=false
rm -f "$(tenant_kubeconfig_path "${name}" "${TCP_NAMESPACE}")"
rm -f "${ROOT}/.kube/rendered/${TCP_NAMESPACE}-${name}.yaml"
log "delete issued; Kamaji removes the control plane pods in the background"
log "watch with: ./scripts/status.sh"
