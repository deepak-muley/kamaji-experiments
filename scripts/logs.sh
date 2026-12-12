#!/usr/bin/env bash
# Tail lab logs.
#
#   ./scripts/logs.sh                  # Kamaji controller
#   ./scripts/logs.sh --tcp demo       # that tenant's control-plane pod

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

ensure_mgmt_kubeconfig

if [[ "${1:-}" == "--tcp" ]]; then
  name="${2:-}"
  [[ -n "${name}" ]] || die "usage: ./scripts/logs.sh --tcp <tenant-name>"
  log "tenant control plane logs for ${TCP_NAMESPACE}/${name}"
  mgmt -n "${TCP_NAMESPACE}" logs "deploy/${name}" --all-containers --tail=200 --prefix=true
  exit 0
fi

if [[ $# -gt 0 ]]; then
  die "usage: ./scripts/logs.sh [--tcp <tenant-name>]"
fi

log "Kamaji controller logs"
if mgmt -n kamaji-system get deploy kamaji >/dev/null 2>&1; then
  mgmt -n kamaji-system logs deploy/kamaji --tail=200
else
  echo "deployment kamaji-system/kamaji not found; workloads:" >&2
  mgmt -n kamaji-system get deploy,sts,pods
  exit 1
fi
