# Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `make preflight` says nested is `N` | Nested KVM disabled | Intel: `echo "options kvm_intel nested=1" \| sudo tee /etc/modprobe.d/kvm-nested.conf` and reboot (AMD: `kvm_amd`). On GCP, the instance must have nested virtualization enabled (infra/gcp-host does this). |
| `make host` waits forever for SSH | Cloud-init network config did not match the NIC | `sudo virsh console pve1`, check `ip a` and `/var/log/cloud-init.log`; MACs must be `52:54:00:10:00:1N`. |
| `hostname --ip-address` check fails | `/etc/hosts` maps the hostname to 127.0.1.1 | Re-run `make proxmox`; the template removes that line. |
| Node unreachable after `ifreload` | Bridge config error, or systemd-networkd still owns the NIC | `sudo virsh console pveN`, inspect `/etc/network/interfaces` (a backup sits next to it) and `systemctl status systemd-networkd`; fix, then `ifreload -a`. |
| `pvecm add` fails | SSH trust or time skew | `ssh root@10.10.0.11` from the joining node must work without a prompt; check `chronyc tracking`. |
| Ceph stuck in `HEALTH_WARN` | Clock skew, too few OSDs, or PGs still peering | `ceph health detail`; give it a few minutes after OSD creation. |
| Terraform 401 or 403 | Token secret missing or role lacks a privilege | Delete `artifacts/pve-terraform-token` and re-run `make api`; on PVE 8 swap `VM.GuestAgent.Audit` for `VM.Monitor`. |
| Terraform image download fails | Node has no internet | From pve1: `curl -I https://cloud-images.ubuntu.com`; the lab-mgmt network must NAT through the host. |
| Kolla `prechecks` fails on interfaces | NIC names differ | `ip a` on the kolla VM; adjust `kolla_aio_mgmt_if` / `kolla_aio_provider_if`. |
| Instances stuck in `BUILD` or very slow | Triple nesting with qemu emulation | Expected to be slow. Use the small CirrOS image; check `openstack compute service list`. |
| Floating IP does not answer ping | Security group or provider bridge | The init script opens ICMP and SSH; check `vmbr1` exists on pve1 and the VM's third NIC is on it. |
| Grafana panels empty | Exporter target down | Prometheus > Status > Targets shows which job failed. |
