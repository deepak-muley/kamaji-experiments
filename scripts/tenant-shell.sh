#!/usr/bin/env bash
# Open a shell on the Kind node with the tenant admin kubeconfig loaded.
# This is the reliable way to poke the tenant API on Docker Desktop.
#
#   ./scripts/tenant-shell.sh
#   ./scripts/tenant-shell.sh payments

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require_cmd docker
require_cmd kubectl

[[ -t 0 && -t 1 ]] || die "tenant-shell needs a TTY; use ./scripts/tenant-kubectl.sh for one-shot commands"

name="${1:-${TCP_NAME}}"
node="$(kind_node)"
kubeconfig="$(write_tenant_kubeconfig "${name}" "${TCP_NAMESPACE}")"

docker inspect "${node}" >/dev/null 2>&1 || die "kind node ${node} is not running"
docker cp "${kubeconfig}" "${node}:/tmp/kamaji-admin.conf" >/dev/null

log "shell on ${node} with KUBECONFIG=/tmp/kamaji-admin.conf (tenant ${TCP_NAMESPACE}/${name})"
log "try: kubectl version && kubectl get nodes && kubectl get ns"
exec docker exec -it "${node}" bash -lc 'export KUBECONFIG=/tmp/kamaji-admin.conf; exec bash'
