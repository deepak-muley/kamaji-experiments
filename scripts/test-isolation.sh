#!/usr/bin/env bash
# Prove two TenantControlPlanes are separate Kubernetes APIs.
# Creates tenant 'demo-b' if needed, creates a namespace on demo, and checks
# that demo-b cannot see it. Leaves demo-b in place so you can inspect both.
#
# Requires the management cluster from ./scripts/up.sh. Image pulls for the
# second control plane can take several minutes the first time.

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require_cmd kubectl
require_cmd docker
ensure_mgmt_kubeconfig

marker="isolation-demo"
other="demo-b"

log "ensuring tenant ${TCP_NAME}"
"${ROOT}/scripts/tenant-create.sh" "${TCP_NAME}"
log "ensuring tenant ${other} (second control plane, same Kubernetes version)"
"${ROOT}/scripts/tenant-create.sh" "${other}"

tk() {
  "${ROOT}/scripts/tenant-kubectl.sh" "$@"
}

log "creating namespace ${marker} on ${TCP_NAME} only"
if ! tk --tcp "${TCP_NAME}" get namespace "${marker}" >/dev/null 2>&1; then
  tk --tcp "${TCP_NAME}" create namespace "${marker}"
fi

if ! tk --tcp "${TCP_NAME}" get namespace "${marker}" >/dev/null 2>&1; then
  die "${TCP_NAME} does not have namespace ${marker}"
fi

other_out="$(tk --tcp "${other}" get namespace "${marker}" 2>&1 || true)"
if printf '%s' "${other_out}" | grep -q 'NotFound'; then
  log "pass: ${other} has no namespace ${marker}"
else
  printf '%s\n' "${other_out}" >&2
  die "expected NotFound from ${other}; the tenant APIs are not isolated"
fi

log "removing namespace ${marker} from ${TCP_NAME}"
tk --tcp "${TCP_NAME}" delete namespace "${marker}" --wait=false >/dev/null

cat <<EOF

Isolation check passed.
${TCP_NAME} and ${other} are different API servers that share the Kind node
only as the place their control-plane pods run.

${other} is still running. Remove it with:
  ./scripts/tenant-delete.sh ${other}

EOF
