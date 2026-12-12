#!/usr/bin/env bash
# Delete the lab Kind cluster and local kubeconfigs under .kube/.
# Only the cluster named by KIND_CLUSTER_NAME (default: kamaji) is removed.

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require_cmd kind

log "deleting kind cluster ${KIND_CLUSTER_NAME}"
if kind get clusters 2>/dev/null | grep -qx "${KIND_CLUSTER_NAME}"; then
  kind delete cluster --name "${KIND_CLUSTER_NAME}"
else
  log "kind cluster ${KIND_CLUSTER_NAME} is not present"
fi

if [[ -d "${ROOT}/.kube" ]]; then
  log "removing ${ROOT}/.kube"
  rm -rf "${ROOT}/.kube"
fi

log "lab torn down"
