#!/usr/bin/env bash
# kubectl against a tenant API.
# Falls back to the Kind node when the LoadBalancer address is not reachable
# from the host (normal on Docker Desktop for Mac).
#
#   ./scripts/tenant-kubectl.sh version
#   ./scripts/tenant-kubectl.sh get nodes
#   ./scripts/tenant-kubectl.sh --tcp payments get ns

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require_cmd kubectl
require_cmd docker
require_cmd curl
tenant_kubectl "$@"
