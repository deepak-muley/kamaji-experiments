#!/usr/bin/env bash
# Create a Kind cluster and install cert-manager, MetalLB, and Kamaji.
# Then create the default TenantControlPlane unless SKIP_TENANT=1.
#
# Re-running is safe: existing cluster and Helm releases are reused.
# Lab only. See docs/kind-lab.md.

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

require_lab_tools

kind_ipv4_gateway() {
  docker network inspect kind | jq -r '
    [.[0].IPAM.Config[]?.Gateway | select(. != null and test("^[0-9]+\\.[0-9]+\\.[0-9]+\\.[0-9]+$"))]
    | first // empty
  '
}

apply_metallb_pool() {
  local gw net
  gw="$(kind_ipv4_gateway)"
  [[ -n "${gw}" ]] || die "could not find an IPv4 gateway on the kind docker network"
  net="$(printf '%s' "${gw}" | sed -E 's|^([0-9]+\.[0-9]+)\..*$|\1|')"
  log "MetalLB address pool ${net}.255.200-${net}.255.250 (kind gateway ${gw})"
  cat <<EOF | mgmt apply -f -
apiVersion: metallb.io/v1beta1
kind: IPAddressPool
metadata:
  name: kind-ip-pool
  namespace: metallb-system
spec:
  addresses:
    - ${net}.255.200-${net}.255.250
---
apiVersion: metallb.io/v1beta1
kind: L2Advertisement
metadata:
  name: kind-l2
  namespace: metallb-system
EOF
}

add_helm_repo() {
  local name="$1"
  local url="$2"
  if ! helm repo add "${name}" "${url}"; then
    helm repo list 2>/dev/null | awk 'NR > 1 {print $1}' | grep -qx "${name}" \
      || die "failed to add helm repo ${name} (${url})"
  fi
}

install_cert_manager() {
  log "installing cert-manager ${CERT_MANAGER_VERSION}"
  add_helm_repo jetstack https://charts.jetstack.io
  helm repo update
  helm_mgmt upgrade --install cert-manager jetstack/cert-manager \
    --namespace cert-manager \
    --create-namespace \
    --version "${CERT_MANAGER_VERSION}" \
    --set crds.enabled=true \
    --wait \
    --timeout 10m
}

install_metallb() {
  log "installing MetalLB ${METALLB_VERSION}"
  mgmt apply -f "https://raw.githubusercontent.com/metallb/metallb/${METALLB_VERSION}/config/manifests/metallb-native.yaml"
  mgmt -n metallb-system rollout status deploy/controller --timeout 5m
  mgmt -n metallb-system rollout status daemonset/speaker --timeout 5m
  apply_metallb_pool
}

install_kamaji() {
  log "installing Kamaji chart ${KAMAJI_CHART_VERSION}"
  add_helm_repo clastix https://clastix.github.io/charts
  helm repo update
  # resources=null matches the Kind guide: drop chart resource limits on a small node.
  # KAMAJI_IMAGE_TAG is optional; the generic guide sets it to latest for the edge channel.
  if [[ -n "${KAMAJI_IMAGE_TAG}" ]]; then
    helm_mgmt upgrade --install kamaji clastix/kamaji \
      --namespace kamaji-system \
      --create-namespace \
      --version "${KAMAJI_CHART_VERSION}" \
      --set 'resources=null' \
      --set "image.tag=${KAMAJI_IMAGE_TAG}" \
      --wait \
      --timeout 10m
  else
    helm_mgmt upgrade --install kamaji clastix/kamaji \
      --namespace kamaji-system \
      --create-namespace \
      --version "${KAMAJI_CHART_VERSION}" \
      --set 'resources=null' \
      --wait \
      --timeout 10m
  fi
  if mgmt -n kamaji-system get statefulset kamaji-etcd >/dev/null 2>&1; then
    mgmt -n kamaji-system rollout status statefulset/kamaji-etcd --timeout 10m
  elif mgmt -n kamaji-system get statefulset etcd >/dev/null 2>&1; then
    mgmt -n kamaji-system rollout status statefulset/etcd --timeout 10m
  fi
  mgmt get crd | grep -E 'kamaji\.clastix\.io' >/dev/null \
    || die "Kamaji CRDs were not installed"
}

create_kind() {
  mkdir -p "$(dirname "${MGMT_KUBECONFIG}")"
  if kind get clusters 2>/dev/null | grep -qx "${KIND_CLUSTER_NAME}"; then
    log "reusing kind cluster ${KIND_CLUSTER_NAME}"
    kind export kubeconfig --name "${KIND_CLUSTER_NAME}" --kubeconfig "${MGMT_KUBECONFIG}"
  else
    log "creating kind cluster ${KIND_CLUSTER_NAME}"
    kind create cluster --name "${KIND_CLUSTER_NAME}" --kubeconfig "${MGMT_KUBECONFIG}"
  fi
  mgmt cluster-info >/dev/null
}

create_kind
install_cert_manager
install_metallb
install_kamaji

log "management cluster is ready (kubeconfig ${MGMT_KUBECONFIG})"
if [[ "${SKIP_TENANT:-0}" == "1" ]]; then
  log "SKIP_TENANT=1, not creating a TenantControlPlane"
  log "next: ./scripts/tenant-create.sh"
else
  "${ROOT}/scripts/tenant-create.sh" "${TCP_NAME}"
fi

cat <<EOF

Lab is up. Kind is for learning only.

  export KUBECONFIG=${MGMT_KUBECONFIG}     # management cluster
  ./scripts/status.sh
  ./scripts/tenant-kubectl.sh version
  ./scripts/tenant-kubectl.sh get nodes    # empty until you join workers
  ./scripts/tenant-shell.sh                # shell on the kind node
  ./scripts/test-isolation.sh              # second tenant, proves separate APIs
  ./scripts/down.sh

EOF
