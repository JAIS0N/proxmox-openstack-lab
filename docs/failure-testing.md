# Failure testing

The point of three nodes is surviving the loss of one. `make chaos` proves it and
writes a timestamped log to `artifacts/`.

## What the script does

1. Records `ceph -s` and `pvecm status` as a baseline.
2. Writes a test object to `vm-pool` with `rados put`.
3. Hard-stops `pve3` with `virsh destroy` (no clean shutdown).
4. Measures how long Ceph takes to report `HEALTH_WARN`.
5. Confirms the Proxmox cluster is still quorate (2 of 3 votes).
6. Reads the old object and writes a new one: with `size 3` and `min_size 2`,
   I/O continues with two replicas.
7. Starts `pve3` again and measures time back to `HEALTH_OK`.

## Expected results

| Check | Expected |
|---|---|
| Cluster quorum | Stays `Quorate: Yes` |
| Ceph health | `HEALTH_WARN` (1 osds down, 1 host down, degraded PGs) |
| Reads and writes | Succeed |
| Alerts | `TargetDown`, `ProxmoxNodeDown`, `CephOSDDown`, `CephMonitorQuorumAtRisk` fire in Alertmanager |
| Recovery | Back to `HEALTH_OK` after pve3 boots and the OSD backfills |

Record your measured times here after the first run.

## More experiments

- **Two nodes down:** quorum is lost and Ceph blocks I/O (`min_size 2` cannot be
  met). This is the expected, safe behavior: no split-brain writes.
- **HA restart:** `ha-manager add vm:202 --state started` on pve1, then power off
  pve2. The monitoring VM restarts on another node because its disk is on Ceph.
- **Live migration:** `qm migrate 202 pve3 --online` moves the running monitoring
  VM without downtime; only memory is copied because the disk is shared.
- **OSD failure only:** `systemctl stop ceph-osd@<id>` on one node to see a disk
  failure without losing the node.
