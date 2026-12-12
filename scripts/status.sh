#!/usr/bin/env bash
# Show Kamaji lab health: CRDs, datastores, tenant control planes, and pods.

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

ensure_mgmt_kubeconfig

section() {
  printf '\n## %s\n' "$*"
}

section "management context"
echo "kubeconfig: ${MGMT_KUBECONFIG}"
mgmt cluster-info || true

section "Kamaji CRDs"
mgmt get crd | grep -E 'kamaji\.clastix\.io' || echo "(no Kamaji CRDs)"

section "DataStores"
mgmt get datastore -o wide || true

section "TenantControlPlanes"
mgmt get tenantcontrolplane -A -o wide || true

section "pods"
mgmt get pods -A -o wide || true
