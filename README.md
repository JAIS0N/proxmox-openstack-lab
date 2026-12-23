# proxmox-openstack-lab

[![CI](https://github.com/JAIS0N/proxmox-openstack-lab/actions/workflows/ci.yml/badge.svg)](https://github.com/JAIS0N/proxmox-openstack-lab/actions/workflows/ci.yml)

A private cloud built entirely from Git: a three-node **Proxmox VE** cluster with
hyper-converged **Ceph**, **OpenStack** deployed on it with **Kolla-Ansible**, VMs
provisioned by **Terraform**, everything configured by **Ansible**, and
**Prometheus + Grafana** alerting on every layer.

One command per layer, every step idempotent, and a failure test that powers off
a node to prove the cluster keeps serving.

```
make preflight host proxmox ceph api vms openstack monitoring verify
make chaos
```

---

## What it builds

| Layer | Components |
|---|---|
| Lab host | Ubuntu 24.04, KVM, libvirt; 3 isolated networks (management, Ceph, provider) |
| Virtualization | 3 nested **Proxmox VE 9** nodes on Debian 13, one corosync cluster |
| Storage | **Ceph Squid**: 3 monitors, 3 managers, 3 OSDs, replicated RBD pool (size 3, min_size 2) |
| Provisioning | **Terraform** (`bpg/proxmox`) creates the OpenStack and monitoring VMs on Ceph from an Ubuntu 24.04 cloud image |
| Cloud | **OpenStack 2026.1** all-in-one via **Kolla-Ansible**: Keystone, Nova, Neutron (OVS), Glance, Horizon, optional Cinder; external network with floating IPs; a test instance |
| Observability | **Prometheus**, **Alertmanager**, **Grafana**, node exporters, Ceph mgr metrics, Proxmox API exporter, blackbox HTTP probes; 10 alert rules and a provisioned dashboard |

```mermaid
flowchart TB
  subgraph HOST["Lab host: Ubuntu 24.04 + KVM (64 GB)"]
    subgraph PVE["Proxmox VE 9 cluster"]
      N1["pve1"] --- CEPH[("Ceph RBD<br/>size 3")]
      N2["pve2"] --- CEPH
      N3["pve3"] --- CEPH
    end
  end
  CEPH --> K["kolla VM<br/>OpenStack all-in-one"]
  CEPH --> M["monitor VM<br/>Prometheus + Grafana"]
  K --> I["demo-vm<br/>floating IP"]
  M -. alerts on .-> PVE
  M -. probes .-> K
```

Full diagrams, IP plan and memory budget: [docs/architecture.md](docs/architecture.md).

## Status

| Part | State |
|---|---|
| Code for every layer | Complete |
| Static checks (yamllint, ansible-lint `production` profile, Ansible syntax, template rendering, shellcheck, `terraform validate`, `promtool`) | Run in CI on every push |
| End-to-end deployment | Needs a 64 GB host with nested virtualization ([docs/cloud-host.md](docs/cloud-host.md)); results and timings go in [docs/failure-testing.md](docs/failure-testing.md) after the first full run |

## Requirements

- **Host:** 8+ vCPU with VT-x/AMD-V, **64 GB RAM**, 400 GB disk, nested
  virtualization enabled, Ubuntu 24.04.
  No machine like that? [infra/gcp-host](infra/gcp-host) creates one on Google
  Cloud with Terraform (Spot VM, nested virtualization, SSH-only firewall).
- **Tools on the host:** `ansible-core`, `terraform` (1.6+), `make`, `git`.
- **Internet access** from the host (Debian, Proxmox, Ubuntu and Kolla images).

## Quick start

```bash
git clone https://github.com/JAIS0N/proxmox-openstack-lab && cd proxmox-openstack-lab
make preflight   # checks CPU flags, nested virtualization, RAM, disk, tools
make host        # libvirt networks + 3 Debian 13 VMs via cloud-init
make proxmox     # Proxmox VE 9 on Debian, bridges, 3-node cluster
make ceph        # mons, mgrs, OSDs, replicated pool registered as Proxmox storage
make api         # least-privilege API tokens, Terraform variables from inventory
make vms         # terraform apply: OpenStack VM + monitoring VM on Ceph
make openstack   # Kolla-Ansible all-in-one, networks, router, image, test VM
make monitoring  # Prometheus, Alertmanager, Grafana
make verify      # health-checks every layer
```

Step-by-step details, expected output and checks for each step:
[docs/build-guide.md](docs/build-guide.md).

| UI | Address | Login |
|---|---|---|
| Proxmox VE | https://10.10.0.11:8006 | `root` (set a password on pve1 with `passwd`) |
| OpenStack Horizon | http://10.10.0.50 | `admin` / `keystone_admin_password` from `/etc/kolla/passwords.yml` |
| Grafana | http://10.10.0.60:3000 | `admin` / `artifacts/grafana-admin-password` |
| Prometheus | http://10.10.0.60:9090 | none |
| Alertmanager | http://10.10.0.60:9093 | none |

On a cloud host, `scripts/tunnel.sh lab@<ip>` forwards all of these to `localhost`.

## How it works

1. **Lab host** (`ansible/roles/lab_host`): installs KVM and libvirt, creates the
   management (NAT), Ceph (isolated) and provider (NAT) networks, builds
   cloud-init seed ISOs, and boots three Debian 13 VMs with fixed MAC addresses,
   an OS disk and a dedicated OSD disk each.
2. **Proxmox VE** (`pve_install`, `pve_network`, `pve_cluster`): follows the official
   Debian 13 install procedure (verified archive key, Proxmox kernel, enterprise
   repos disabled), finds NICs by MAC, writes `vmbr0`/`vmbr1`/`vmbr2`, sets up
   root SSH trust and joins nodes into one corosync cluster one at a time.
3. **Ceph** (`pve_ceph`): `pveceph` installs Squid, initializes Ceph on the
   dedicated network, creates monitors and managers one node at a time, one OSD
   per node, caps OSD memory, enables the Prometheus mgr module, and creates the
   `vm-pool` pool as Proxmox storage. Waits for `HEALTH_OK`.
4. **API access** (`pve_api`): a custom `TerraformProv` role with only the
   privileges the provider needs, a read-only `PVEAuditor` user for the exporter,
   and API tokens saved to `artifacts/` (gitignored). Renders
   `lab.auto.tfvars.json` from the inventory so IPs live in one place.
5. **Terraform** (`terraform/proxmox-vms`): downloads the Ubuntu 24.04 cloud
   image to each node and creates the VMs on Ceph with cloud-init networking and
   SSH keys. NIC order is fixed: management, Ceph, provider.
6. **OpenStack** (`kolla_aio`, `openstack_init`): installs Kolla-Ansible in a
   virtualenv, renders `globals.yml`, runs bootstrap-servers, prechecks, deploy and
   post-deploy (each stage resumable), then creates an external flat network,
   tenant network, router, CirrOS image, flavor, key pair and a test instance with
   a floating IP. Optionally stores Glance images and Cinder volumes in the
   Proxmox Ceph cluster with pool-scoped client keys.
7. **Monitoring** (`monitoring`): Docker Compose stack with Prometheus,
   Alertmanager, Grafana (datasource and dashboard provisioned), the Proxmox API
   exporter and blackbox probes for the Proxmox UI, Keystone and Horizon.

## Alerts

| Alert | Fires when |
|---|---|
| `TargetDown` | A node exporter or the Proxmox exporter stops answering for 2 minutes |
| `EndpointDown` | The Proxmox UI, Keystone or Horizon fails its HTTP probe for 2 minutes |
| `ProxmoxNodeDown` | The cluster reports a node offline |
| `CephHealthWarning` / `CephHealthError` | Ceph is `HEALTH_WARN` for 5 minutes / `HEALTH_ERR` for 1 minute |
| `CephOSDDown` | An OSD is down for 2 minutes |
| `CephMonitorQuorumAtRisk` | Fewer than 3 monitors are in quorum |
| `CephPoolNearlyFull` | A pool is over 75% used |
| `HostMemoryHigh` / `HostDiskAlmostFull` | Memory above 92% / a filesystem under 10% free |

## Failure testing

`make chaos` hard-stops `pve3`, then checks that the cluster stays quorate, that
Ceph keeps serving reads and writes with two of three replicas, that the alerts
fire, and how long recovery to `HEALTH_OK` takes. Each run is logged to
`artifacts/`. More experiments (two nodes down, HA restart, live migration):
[docs/failure-testing.md](docs/failure-testing.md).

## Repository layout

```
.
├── Makefile                     one target per layer, plus lint, chaos, teardown
├── inventory/
│   ├── hosts.yml                every machine and its IPs (single source of truth)
│   └── group_vars/all.yml       networks, versions, VM sizes, feature flags
├── ansible/
│   ├── playbooks/               00-host ... 60-monitoring, 99-teardown
│   └── roles/
│       ├── lab_host             KVM, libvirt networks, nested Proxmox VMs
│       ├── pve_install          Proxmox VE 9 on Debian 13
│       ├── pve_network          bridges, NICs found by MAC
│       ├── pve_cluster          SSH trust, pvecm create/add, quorum check
│       ├── pve_ceph             monitors, managers, OSDs, pool
│       ├── pve_api              least-privilege tokens, Terraform variables
│       ├── node_exporter        host metrics
│       ├── kolla_aio            Kolla-Ansible all-in-one
│       ├── pve_ceph_openstack   optional Ceph backend for Glance and Cinder
│       ├── openstack_init       networks, image, flavor, test instance
│       ├── monitoring           Prometheus, Alertmanager, Grafana, exporters
│       └── lab_teardown         removes nested VMs and networks
├── terraform/proxmox-vms/       bpg/proxmox: image download, VMs on Ceph
├── infra/gcp-host/              optional cloud lab host with nested virtualization
├── scripts/                     preflight, verify, chaos-node-down, tunnel
├── tests/render-templates.yml   renders every template from the inventory and validates it
├── docs/                        architecture, build guide, failure testing, troubleshooting
└── .github/workflows/ci.yml     static checks on every push
```

## Configuration

Everything you are likely to change is in `inventory/group_vars/all.yml` and
`inventory/hosts.yml`:

| Variable | Default | Meaning |
|---|---|---|
| `vm_memory_mb` (per node) | 26/14/10 GB | RAM for each Proxmox node |
| `lab_vms` | kolla 16 GB, monitor 4 GB | VMs Terraform creates on the cluster |
| `ceph_release` | `squid` | Ceph version installed by `pveceph` |
| `ceph_osd_memory_target_bytes` | 2 GiB | Memory cap per OSD |
| `openstack_release` / `kolla_ansible_ref` | `2026.1` / `stable/2026.1` | OpenStack release |
| `nova_virt_type` | `qemu` | `kvm` only if nested KVM works inside the OpenStack VM |
| `openstack_use_pve_ceph` | `false` | Store Glance images and Cinder volumes in Proxmox Ceph |

## Development

```bash
pip install ansible-core ansible-lint yamllint shellcheck-py
make lint
```

`make lint` runs yamllint, ansible-lint (production profile), renders every
template from the inventory with dummy secrets and validates the YAML/JSON,
shellcheck, `terraform fmt` and `promtool check rules`. CI also runs
`terraform validate` for both Terraform roots.

## Design decisions and limits

Why Debian instead of the ISO, why three nodes, why `min_size 2`, why NICs are
found by MAC, why qemu emulation for instances, and what this lab does not prove:
[docs/design-decisions.md](docs/design-decisions.md).

## Troubleshooting

Common failures and fixes for each step: [docs/troubleshooting.md](docs/troubleshooting.md).

## Cleaning up

```bash
make destroy-vms   # Terraform VMs
make teardown      # nested Proxmox nodes and networks (keeps the Debian base image)
terraform -chdir=infra/gcp-host destroy   # if you used the cloud host
```

## License

MIT
