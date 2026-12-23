# Build guide

Every step is idempotent: if one fails, fix the cause and run the same step again.
Times are estimates for an 8 vCPU / 64 GB host; the OpenStack step depends mostly
on how fast container images download.

## 0. Tools on the lab host

```bash
sudo apt update
sudo apt install -y python3-pip python3-venv git make curl unzip
python3 -m venv ~/lab-venv && source ~/lab-venv/bin/activate
pip install ansible-core
# Terraform: follow https://developer.hashicorp.com/terraform/install (apt repository)
git clone https://github.com/JAIS0N/proxmox-openstack-lab && cd proxmox-openstack-lab
```

Ansible needs root on the lab host for libvirt. On a cloud VM passwordless sudo
already works. On your own machine add `-K` (`make host PLAY="ansible-playbook -K -i inventory/hosts.yml"`)
or export `ANSIBLE_BECOME_ASK_PASS=true`.

## 1. Preflight (seconds)

```bash
make preflight
```

Fails early if nested virtualization is off, RAM is under about 56 GB, or tools are missing.

## 2. Lab host and nested nodes (about 10 minutes)

```bash
make host
```

Check: `sudo virsh list` shows `pve1 pve2 pve3` running, and
`ssh -i ~/.ssh/lab_ed25519 root@10.10.0.11 hostname` prints `pve1`.

## 3. Proxmox VE cluster (about 20-30 minutes)

```bash
make proxmox
```

Installs the Proxmox kernel (one reboot per node), Proxmox VE, the three bridges,
then creates the cluster on pve1 and joins pve2 and pve3 one at a time.

Check: `ssh root@10.10.0.11 pvecm status` shows `Quorate: Yes` and 3 nodes.
The UI is at https://10.10.0.11:8006 (through `scripts/tunnel.sh` on a cloud host).
The root user has no password; set one with `passwd` on pve1 to log in to the UI.

## 4. Ceph (about 10-15 minutes)

```bash
make ceph
```

Check: `ssh root@10.10.0.11 ceph -s` shows `HEALTH_OK`, 3 mons, 3 OSDs up and in,
and the `vm-pool` storage appears under Datacenter > Storage.

## 5. API tokens and Terraform variables (seconds)

```bash
make api
```

Creates `terraform@pve` (custom least-privilege role) and `prometheus@pve`
(`PVEAuditor`) with API tokens. Secrets go to `artifacts/` (gitignored), and
`terraform/proxmox-vms/lab.auto.tfvars.json` is rendered from the inventory.

## 6. VMs with Terraform (about 5-10 minutes)

```bash
make vms
```

Review the plan, type `yes`. Check: `terraform -chdir=terraform/proxmox-vms output`
and `ssh -i ~/.ssh/lab_ed25519 ubuntu@10.10.0.50 hostname`.

## 7. OpenStack with Kolla-Ansible (about 45-90 minutes)

```bash
make openstack
```

Runs `bootstrap-servers`, `prechecks`, `deploy` and `post-deploy` (logs in
`/var/log/kolla-*.log` on the kolla VM), then `lab-openstack-init` creates:

- `public` external flat network on `physnet1` with floating IPs 10.30.0.100-200
- `demo-net` 192.168.100.0/24, `demo-router`
- `cirros` image, `m1.tiny` flavor, `lab-key` key pair
- `demo-vm` with a floating IP

Check from the kolla VM:

```bash
sudo -i
export PATH=/opt/kolla-venv/bin:$PATH OS_CLOUD=kolla-admin
openstack server list
ping -c 3 <floating-ip>      # from the lab host
```

Horizon is at http://10.10.0.50 (user `admin`, password `keystone_admin_password`
in `/etc/kolla/passwords.yml` on the kolla VM).

### Optional: Glance and Cinder on the Proxmox Ceph cluster

Set `openstack_use_pve_ceph: true` in `inventory/group_vars/all.yml` before
`make openstack`. Ansible creates `images` and `volumes` pools, scoped
`client.glance` and `client.cinder` keys, and installs the files Kolla expects in
`/etc/kolla/config`. Compare file names with the Kolla-Ansible "External Ceph"
guide for your release.

## 8. Monitoring (about 5 minutes)

```bash
make monitoring
```

Grafana is at http://10.10.0.60:3000 (user `admin`, password in
`artifacts/grafana-admin-password`). The "Lab overview" dashboard shows Ceph
health, OSDs, monitor quorum, Proxmox nodes, endpoint probes and host usage.
Prometheus is on :9090 and Alertmanager on :9093.

## 9. Verify and break it

```bash
make verify   # checks every layer
make chaos    # powers off pve3, proves reads/writes continue, waits for recovery
```

## Rebuild or clean up

```bash
make destroy-vms   # Terraform VMs only
make teardown      # nested Proxmox nodes and networks (keeps the Debian image)
```

On a cloud host, stop the VM between sessions (`gcloud compute instances stop ...`)
or `terraform -chdir=infra/gcp-host destroy` when you are done.
