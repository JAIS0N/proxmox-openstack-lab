#!/usr/bin/env bash
# End-to-end health check of every layer. Run on the lab host.
set -uo pipefail

KEY="${LAB_SSH_KEY:-$HOME/.ssh/lab_ed25519}"
PVE1="${PVE1:-10.10.0.11}"
KOLLA="${KOLLA:-10.10.0.50}"
MONITOR="${MONITOR:-10.10.0.60}"
SSH=(ssh -i "$KEY" -o BatchMode=yes -o StrictHostKeyChecking=no -o ConnectTimeout=10)
fail=0

check() {
  local name="$1"; shift
  if out=$("$@" 2>&1); then
    printf '  [ok]   %-28s %s\n' "$name" "$(echo "$out" | head -1)"
  else
    printf '  [FAIL] %-28s %s\n' "$name" "$(echo "$out" | tail -1)"; fail=1
  fi
}

echo "== Proxmox and Ceph"
check "cluster quorate"      "${SSH[@]}" root@"$PVE1" "pvecm status | grep -E 'Quorate:\s+Yes'"
check "3 nodes online"       "${SSH[@]}" root@"$PVE1" "test \$(pvesh get /cluster/status --output-format json | grep -o '\"online\":1' | wc -l) -ge 3 && echo 3 online"
check "ceph HEALTH_OK"       "${SSH[@]}" root@"$PVE1" "ceph health | grep HEALTH_OK"
check "3 OSDs up and in"     "${SSH[@]}" root@"$PVE1" "ceph osd stat | grep -E '3 osds: 3 up.*3 in'"
check "terraform VMs running" "${SSH[@]}" root@"$PVE1" "test \$(pvesh get /cluster/resources --type vm --output-format json | grep -o '\"status\":\"running\"' | wc -l) -ge 2 && echo running"

echo "== OpenStack"
OS="sudo env PATH=/opt/kolla-venv/bin:\$PATH OS_CLOUD=kolla-admin openstack"
check "keystone token"       "${SSH[@]}" ubuntu@"$KOLLA" "$OS token issue -f value -c expires"
check "compute service up"   "${SSH[@]}" ubuntu@"$KOLLA" "$OS compute service list -f value -c State | grep -c up"
check "network agents alive" "${SSH[@]}" ubuntu@"$KOLLA" "$OS network agent list -f value -c Alive | grep -vc False"
check "demo-vm ACTIVE"       "${SSH[@]}" ubuntu@"$KOLLA" "$OS server show demo-vm -f value -c status | grep ACTIVE"

echo "== Monitoring"
check "prometheus ready"     curl -fsS "http://$MONITOR:9090/-/ready"
check "grafana healthy"      curl -fsS "http://$MONITOR:3000/api/health"
check "no targets down"      bash -c "curl -fsS 'http://$MONITOR:9090/api/v1/query?query=count(up==0)' | grep -q '\"result\":\[\]' && echo 'all targets up'"

if (( fail )); then echo "Some checks failed. See docs/troubleshooting.md"; else echo "All checks passed."; fi
exit "$fail"
