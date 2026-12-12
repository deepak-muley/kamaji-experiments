#!/usr/bin/env bash
# Write the tenant admin kubeconfig to .kube/tenants/ and print the path.
#
#   ./scripts/tenant-kubeconfig.sh
#   ./scripts/tenant-kubeconfig.sh payments

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require_cmd kubectl
name="${1:-${TCP_NAME}}"
path="$(write_tenant_kubeconfig "${name}" "${TCP_NAMESPACE}")"
printf '%s\n' "${path}"
cat <<EOF >&2
Management cluster stays on ${MGMT_KUBECONFIG}.
This file talks only to tenant ${TCP_NAMESPACE}/${name}.
On Docker Desktop the MetalLB address is often unreachable from the host.
Use ./scripts/tenant-kubectl.sh or ./scripts/tenant-shell.sh in that case.
EOF
