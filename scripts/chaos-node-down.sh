#!/usr/bin/env bash
# Failure test: power off one Proxmox node and prove the cluster keeps serving.
# Records timings to artifacts/chaos-<timestamp>.log. Run on the lab host.
set -euo pipefail

NODE="${1:-pve3}"
KEY="${LAB_SSH_KEY:-$HOME/.ssh/lab_ed25519}"
PVE1="${PVE1:-10.10.0.11}"
POOL="${CEPH_POOL:-vm-pool}"
SSH=(ssh -i "$KEY" -o BatchMode=yes -o StrictHostKeyChecking=no -o ConnectTimeout=10 root@"$PVE1")
LOG="$(dirname "$0")/../artifacts/chaos-$(date +%Y%m%d-%H%M%S).log"
mkdir -p "$(dirname "$LOG")"
exec > >(tee -a "$LOG") 2>&1

ts() { date +%s; }
say() { printf '[%s] %s\n' "$(date +%T)" "$*"; }

if [ "$NODE" = "pve1" ]; then echo "Pick pve2 or pve3; this script talks to the cluster through pve1."; exit 1; fi

say "Baseline"
"${SSH[@]}" "ceph -s | sed -n '1,12p'; pvecm status | grep -E 'Quorate|Nodes'"

say "Writing a test object before the failure"
"${SSH[@]}" "echo before-failure > /tmp/chaos.txt && rados -p $POOL put chaos-before /tmp/chaos.txt"

say "Powering off $NODE (hard stop, like pulling the plug)"
t0=$(ts)
sudo virsh destroy "$NODE"

say "Waiting for Ceph to notice the missing OSD"
until grep -q HEALTH_WARN <<<"$("${SSH[@]}" "ceph health")"; do sleep 3; done
say "Ceph degraded after $(( $(ts) - t0 ))s"
"${SSH[@]}" "ceph health detail | head -8"

say "Cluster must stay quorate (2 of 3 votes)"
"${SSH[@]}" "pvecm status | grep -E 'Quorate:\s+Yes'"

say "Reads and writes must still work with 2 of 3 replicas (min_size 2)"
"${SSH[@]}" "rados -p $POOL get chaos-before /tmp/chaos-read.txt && cat /tmp/chaos-read.txt"
"${SSH[@]}" "echo during-failure > /tmp/chaos2.txt && rados -p $POOL put chaos-during /tmp/chaos2.txt && echo write ok"

say "Powering $NODE back on"
t1=$(ts)
sudo virsh start "$NODE"

say "Waiting for HEALTH_OK"
until grep -q HEALTH_OK <<<"$("${SSH[@]}" "ceph health" 2>/dev/null)"; do sleep 10; done
say "Recovered to HEALTH_OK $(( $(ts) - t1 ))s after power-on"

"${SSH[@]}" "rados -p $POOL rm chaos-before; rados -p $POOL rm chaos-during"
say "Done. Log saved to $LOG"
