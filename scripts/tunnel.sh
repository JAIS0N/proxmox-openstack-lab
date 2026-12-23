#!/usr/bin/env bash
# Open the lab UIs from your laptop when the lab host is a cloud VM.
# Usage: scripts/tunnel.sh lab@<external-ip>
set -euo pipefail
TARGET="${1:?usage: tunnel.sh user@lab-host}"
cat <<MSG
Forwarding (leave this running):
  https://localhost:8006  Proxmox VE (pve1)
  http://localhost:8080   OpenStack Horizon
  http://localhost:3000   Grafana (user admin, password in artifacts/grafana-admin-password on the lab host)
  http://localhost:9090   Prometheus
  http://localhost:9093   Alertmanager
MSG
exec ssh -N \
  -L 8006:10.10.0.11:8006 \
  -L 8080:10.10.0.50:80 \
  -L 3000:10.10.0.60:3000 \
  -L 9090:10.10.0.60:9090 \
  -L 9093:10.10.0.60:9093 \
  "$TARGET"
