#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# start_colima.sh
#
# Create (or recreate) a dedicated Colima VM with Kubernetes (k3s) for the cp-flink demo.
# It uses its own Colima profile so that the existing "default" VM, and anything running in it
# (for example the kind-flink-demo cluster), is never touched.
#
# Usage: ./start_colima.sh [start|recreate|stop|delete|status]
#   start      Start the profile (create it if it does not exist). Default.
#   recreate   Delete the profile, then create it again from scratch.
#   stop       Stop the VM, keep its disk.
#   delete     Delete the VM and its disk.
#   status     Show the profile, the node and the kubectl context.
#
# Settings (environment variables):
#   COLIMA_PROFILE=j9r           profile name (default); the kubectl context becomes colima-<profile>
#   VM_CPUS=8 VM_MEMORY=16 VM_DISK=60   CPUs, memory (GiB) and disk (GiB) of the VM
#   VM_TYPE=vz                   vz, qemu or krunkit
#   MOUNT_TYPE=virtiofs          virtiofs requires VM_TYPE=vz; use sshfs or 9p with qemu
#   K8S_VERSION=                 k3s version (empty: the colima default)
#   VM_MOUNTS=                   extra host folders to share with the VM, as colima --mount values,
#                                space separated (for example "/path/to/data:w"); applied at VM creation
# ---------------------------------------------------------------------------
set -euo pipefail

PROFILE="${COLIMA_PROFILE:-j9r}"
VM_CPUS="${VM_CPUS:-8}"
VM_MEMORY="${VM_MEMORY:-16}"
VM_DISK="${VM_DISK:-60}"
VM_TYPE="${VM_TYPE:-vz}"
MOUNT_TYPE="${MOUNT_TYPE:-virtiofs}"
K8S_VERSION="${K8S_VERSION:-}"
VM_MOUNTS="${VM_MOUNTS:-}"

if [[ "$PROFILE" == "default" ]]; then
  echo "Refusing to manage the 'default' profile: it may hold other clusters. Set COLIMA_PROFILE." >&2
  exit 1
fi

# Colima names the kubectl context "colima" for the default profile and "colima-<profile>" otherwise.
CONTEXT="colima-${PROFILE}"

for tool in colima kubectl; do
  command -v "$tool" > /dev/null || { echo "$tool is required" >&2; exit 1; }
done

profile_exists() {
  colima list 2>/dev/null | awk 'NR>1 {print $1}' | grep -qx "$PROFILE"
}

profile_running() {
  colima list 2>/dev/null | awk -v p="$PROFILE" 'NR>1 && $1 == p && $2 == "Running" {found=1} END {exit !found}'
}

vm_stop() {
  if profile_running; then
    echo "==> Stopping Colima profile '$PROFILE' ..."
    colima stop -p "$PROFILE"
  else
    echo "Profile '$PROFILE' is not running."
  fi
}

vm_delete() {
  if profile_exists; then
    echo "==> Deleting Colima profile '$PROFILE' (VM and disk) ..."
    colima delete -p "$PROFILE" --force
  else
    echo "Profile '$PROFILE' does not exist."
  fi
}

vm_start() {
  local args=(start -p "$PROFILE" --cpus "$VM_CPUS" --memory "$VM_MEMORY" --disk "$VM_DISK"
              --vm-type "$VM_TYPE" --mount-type "$MOUNT_TYPE" --runtime docker --kubernetes --verbose)
  [[ -n "$K8S_VERSION" ]] && args+=(--kubernetes-version "$K8S_VERSION")
  for m in $VM_MOUNTS; do args+=(--mount "$m"); done

  echo "==> Starting Colima profile '$PROFILE': ${VM_CPUS} CPUs, ${VM_MEMORY} GiB, ${VM_DISK} GiB disk, ${VM_TYPE}, k3s"
  colima "${args[@]}"

  # k3s on the old VM crash-looped with "inotify_init: too many open files" (the limit was 128 inotify
  # instances). Raise it in this VM and persist it, so that running more containers later does not
  # starve the kubelet.
  echo "==> Raising inotify limits in the VM ..."
  colima ssh -p "$PROFILE" -- sudo sh -c \
    'printf "fs.inotify.max_user_instances=1024\nfs.inotify.max_user_watches=1048576\n" > /etc/sysctl.d/99-inotify.conf && sysctl --system > /dev/null'

  echo "==> Waiting for the node to be Ready (context $CONTEXT) ..."
  kubectl --context "$CONTEXT" wait --for=condition=Ready node --all --timeout=180s
}

vm_status() {
  colima list
  echo ""
  if profile_running; then
    kubectl --context "$CONTEXT" get nodes -o wide
    echo ""
    echo "inotify limits in the VM:"
    colima ssh -p "$PROFILE" -- sysctl fs.inotify.max_user_instances fs.inotify.max_user_watches
  else
    echo "Profile '$PROFILE' is not running."
  fi
}

case "${1:-start}" in
  start)    vm_start ;;
  recreate) vm_delete; vm_start ;;
  stop)     vm_stop; exit 0 ;;
  delete)   vm_delete; exit 0 ;;
  status)   vm_status; exit 0 ;;
  *)        echo "Usage: $0 [start|recreate|stop|delete|status]" >&2; exit 1 ;;
esac

echo ""
echo "==> Ready. kubectl context: $CONTEXT"
kubectl --context "$CONTEXT" get nodes
echo ""
echo "Docker now points at this VM too (colima activates its docker context). To go back to the"
echo "other VM: docker context use colima   (the default profile), and kubectl config use-context <name>."
echo ""
echo "Next: install the operators (cert-manager, CFK, CMF) as in deployment/k8s/cmf and deployment/k8s/cfk,"
echo "then rerun plan sub-task 1 against context $CONTEXT."
