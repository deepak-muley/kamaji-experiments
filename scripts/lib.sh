# Shared helpers for the Kind lab. Source this file; do not execute it.
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  echo "source scripts/lib.sh from another script; do not execute it" >&2
  exit 1
fi

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

KIND_CLUSTER_NAME="${KIND_CLUSTER_NAME:-kamaji}"
MGMT_KUBECONFIG="${MGMT_KUBECONFIG:-${ROOT}/.kube/management.kubeconfig}"

CERT_MANAGER_VERSION="${CERT_MANAGER_VERSION:-v1.18.3}"
METALLB_VERSION="${METALLB_VERSION:-v0.15.3}"
KAMAJI_CHART_VERSION="${KAMAJI_CHART_VERSION:-0.0.0+latest}"
# Empty keeps the chart default. Set to latest to match the generic install guide.
KAMAJI_IMAGE_TAG="${KAMAJI_IMAGE_TAG:-}"

TCP_NAMESPACE="${TCP_NAMESPACE:-tenants}"
TCP_NAME="${TCP_NAME:-demo}"
TCP_REPLICAS="${TCP_REPLICAS:-1}"
KUBERNETES_VERSION="${KUBERNETES_VERSION:-v1.36.3}"

TENANT_KUBE_DIR="${ROOT}/.kube/tenants"

log() {
  printf '==> %s\n' "$*"
}

die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "missing '$1' (install it and re-run)"
}

require_lab_tools() {
  require_cmd docker
  require_cmd kind
  require_cmd helm
  require_cmd kubectl
  require_cmd jq
  require_cmd curl
  docker info >/dev/null 2>&1 || die "docker is not running"
}

# Management-cluster kubectl/helm. Isolated from the caller's kubeconfig.
mgmt() {
  kubectl --kubeconfig "${MGMT_KUBECONFIG}" "$@"
}

helm_mgmt() {
  helm --kubeconfig "${MGMT_KUBECONFIG}" "$@"
}

ensure_mgmt_kubeconfig() {
  [[ -f "${MGMT_KUBECONFIG}" ]] || die "management kubeconfig missing; run ./scripts/up.sh first"
  mkdir -p "$(dirname "${MGMT_KUBECONFIG}")"
}

kind_node() {
  echo "${KIND_CLUSTER_NAME}-control-plane"
}

valid_dns_label() {
  local name="$1"
  [[ "${name}" =~ ^[a-z]([-a-z0-9]*[a-z0-9])?$ ]]
}

tenant_kubeconfig_path() {
  local name="${1:-${TCP_NAME}}"
  local ns="${2:-${TCP_NAMESPACE}}"
  echo "${TENANT_KUBE_DIR}/${ns}-${name}.conf"
}

# Render manifests/tenant-control-plane.yaml with lab overrides.
render_tenant_manifest() {
  local name="$1"
  local ns="$2"
  local replicas="$3"
  local version="$4"
  local dest="$5"

  valid_dns_label "${name}" || die "tenant name '${name}' must be a DNS label"
  valid_dns_label "${ns}" || die "namespace '${ns}' must be a DNS label"
  [[ "${replicas}" =~ ^[0-9]+$ ]] || die "replicas must be an integer"
  [[ "${version}" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "kubernetes version must look like v1.36.3"

  mkdir -p "$(dirname "${dest}")"
  sed \
    -e "s/^  name: .*/  name: ${name}/" \
    -e "s/^  namespace: .*/  namespace: ${ns}/" \
    -e "s/tenant.clastix.io: .*/tenant.clastix.io: ${name}/" \
    -e "s/replicas: .*/replicas: ${replicas}/" \
    -e "s/version: .*/version: \"${version}\"/" \
    "${ROOT}/manifests/tenant-control-plane.yaml" > "${dest}"
}

tcp_status() {
  local name="$1"
  local ns="$2"
  mgmt -n "${ns}" get tenantcontrolplane "${name}" \
    -o jsonpath='{.status.kubernetesResources.version.status}' 2>/dev/null || true
}

wait_for_tcp() {
  local name="$1"
  local ns="$2"
  local timeout="${3:-900}"
  local start status
  start="$(date +%s)"
  log "waiting up to ${timeout}s for TenantControlPlane ${ns}/${name} to become Ready"
  while true; do
    status="$(tcp_status "${name}" "${ns}")"
    if [[ "${status}" == "Ready" ]]; then
      mgmt -n "${ns}" get tenantcontrolplane "${name}"
      return 0
    fi
    if (( "$(date +%s)" - start > timeout )); then
      echo "timed out waiting for ${ns}/${name} (last status: '${status:-<empty>}')" >&2
      mgmt -n "${ns}" describe tenantcontrolplane "${name}" || true
      mgmt -n "${ns}" get events --sort-by='.lastTimestamp' || true
      return 1
    fi
    printf '    status=%s\n' "${status:-<pending>}"
    sleep 5
  done
}

write_tenant_kubeconfig() {
  local name="${1:-${TCP_NAME}}"
  local ns="${2:-${TCP_NAMESPACE}}"
  local secret dest raw attempt
  ensure_mgmt_kubeconfig
  dest="$(tenant_kubeconfig_path "${name}" "${ns}")"
  secret=""
  for attempt in 1 2 3 4 5 6 7 8 9 10; do
    secret="$(mgmt -n "${ns}" get tenantcontrolplane "${name}" \
      -o jsonpath='{.status.kubeconfig.admin.secretName}' 2>/dev/null || true)"
    [[ -n "${secret}" ]] && break
    sleep 2
  done
  [[ -n "${secret}" ]] || die "admin kubeconfig secret is not set yet on ${ns}/${name}"
  raw="$(mgmt -n "${ns}" get secret "${secret}" -o jsonpath='{.data.admin\.conf}')"
  [[ -n "${raw}" ]] || die "secret ${ns}/${secret} has no admin.conf key"
  mkdir -p "${TENANT_KUBE_DIR}"
  # macOS base64 uses -D; GNU and current Darwin also accept -d.
  if ! printf '%s' "${raw}" | base64 -d > "${dest}" 2>/dev/null; then
    printf '%s' "${raw}" | base64 -D > "${dest}"
  fi
  grep -q '^apiVersion:' "${dest}" || die "decoded kubeconfig from ${ns}/${secret} is empty or invalid"
  chmod 600 "${dest}"
  echo "${dest}"
}

# Print host:port for the tenant API.
tcp_endpoint() {
  local name="$1"
  local ns="$2"
  mgmt -n "${ns}" get tenantcontrolplane "${name}" \
    -o jsonpath='{.status.controlPlaneEndpoint}'
}

# Return 0 when this machine can open a TCP connection to the tenant API.
endpoint_reachable_from_host() {
  local endpoint="$1"
  local host port
  host="${endpoint%:*}"
  port="${endpoint##*:}"
  [[ -n "${host}" && -n "${port}" && "${host}" != "${port}" ]] || return 1
  curl -sk --connect-timeout 2 --max-time 3 "https://${host}:${port}/readyz" >/dev/null 2>&1
}

# Run kubectl against a tenant.
# On Docker Desktop (macOS and Windows) the MetalLB address is only reachable
# inside the Kind network, so kubectl runs in the Kind node.
tenant_kubectl() {
  local name="${TCP_NAME}"
  local ns="${TCP_NAMESPACE}"
  local kubeconfig endpoint node
  local args=()

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --tcp)
        [[ $# -ge 2 ]] || die "--tcp requires a name"
        name="$2"
        shift 2
        ;;
      --namespace)
        [[ $# -ge 2 ]] || die "--namespace requires a name"
        ns="$2"
        shift 2
        ;;
      *)
        args+=("$1")
        shift
        ;;
    esac
  done

  [[ ${#args[@]} -gt 0 ]] || die "usage: tenant-kubectl.sh [--tcp NAME] [--namespace NS] <kubectl args>"
  kubeconfig="$(write_tenant_kubeconfig "${name}" "${ns}")"
  endpoint="$(tcp_endpoint "${name}" "${ns}")"

  if endpoint_reachable_from_host "${endpoint}"; then
    kubectl --kubeconfig "${kubeconfig}" "${args[@]}"
    return
  fi

  node="$(kind_node)"
  docker inspect "${node}" >/dev/null 2>&1 || die "kind node ${node} is not running"
  docker cp "${kubeconfig}" "${node}:/tmp/kamaji-admin.conf" >/dev/null
  printf '==> API %s is not reachable from the host; running kubectl inside %s\n' "${endpoint}" "${node}" >&2
  # -t only when both streams are a terminal. Command substitution (the isolation
  # test) keeps stdin as a tty while capturing stdout, and docker exec -t then fails.
  if [[ -t 0 && -t 1 ]]; then
    docker exec -it "${node}" kubectl --kubeconfig=/tmp/kamaji-admin.conf "${args[@]}"
  else
    docker exec -i "${node}" kubectl --kubeconfig=/tmp/kamaji-admin.conf "${args[@]}"
  fi
}
