#!/usr/bin/env bash
# Bring the lab up, then hit the tenant API: version, nodes, and readyz.
# This is the "does it work?" path. See docs/kind-lab.md for what to expect.

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

"${ROOT}/scripts/up.sh"
"${ROOT}/scripts/status.sh"

log "tenant API version"
"${ROOT}/scripts/tenant-kubectl.sh" --tcp "${TCP_NAME}" version
log "tenant nodes (empty until a worker joins)"
"${ROOT}/scripts/tenant-kubectl.sh" --tcp "${TCP_NAME}" get nodes
log "tenant readyz"
"${ROOT}/scripts/tenant-kubectl.sh" --tcp "${TCP_NAME}" get --raw=/readyz
printf '\n'
log "play finished"
