#!/usr/bin/env bash
# Checks that this machine can host the lab before anything is installed.
set -euo pipefail

need_mem_gb=56
need_disk_gb=350
fail=0
ok()   { printf '  [ok]   %s\n' "$1"; }
bad()  { printf '  [FAIL] %s\n' "$1"; fail=1; }
warn() { printf '  [warn] %s\n' "$1"; }

echo "Lab host preflight"

if grep -Eq '(vmx|svm)' /proc/cpuinfo; then ok "CPU virtualization flags present"; else bad "No vmx/svm flag: enable VT-x/AMD-V or use a nested-virt cloud VM"; fi

nested=$(cat /sys/module/kvm_intel/parameters/nested 2>/dev/null || cat /sys/module/kvm_amd/parameters/nested 2>/dev/null || echo "missing")
case "$nested" in
  Y|1) ok "Nested virtualization enabled" ;;
  *)   bad "Nested virtualization is '$nested'. Intel: echo 'options kvm_intel nested=1' | sudo tee /etc/modprobe.d/kvm-nested.conf, then reboot" ;;
esac

mem_gb=$(awk '/MemTotal/ {printf "%d", $2/1024/1024}' /proc/meminfo)
if (( mem_gb >= need_mem_gb )); then ok "RAM ${mem_gb} GB"; else bad "RAM ${mem_gb} GB; the lab needs about 64 GB (see docs/cloud-host.md)"; fi

disk_gb=$(df -BG --output=avail /var/lib 2>/dev/null | tail -1 | tr -dc '0-9')
if (( disk_gb >= need_disk_gb )); then ok "Free disk under /var/lib: ${disk_gb} GB"; else warn "Free disk under /var/lib: ${disk_gb} GB (thin disks start small; ${need_disk_gb} GB recommended)"; fi

if grep -q 'VERSION_ID="24.04"' /etc/os-release 2>/dev/null; then ok "Ubuntu 24.04"; else warn "Tested target is Ubuntu 24.04"; fi

for tool in ansible-playbook terraform; do
  if command -v "$tool" >/dev/null; then ok "$tool installed"; else bad "$tool not installed (see README: Install the tools)"; fi
done

exit "$fail"
