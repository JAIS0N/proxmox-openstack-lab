# Architecture

## Layers

The lab nests four layers on one machine. Each layer is built by a separate,
re-runnable step.

```mermaid
flowchart TB
  subgraph L0["Layer 0: lab host (Ubuntu 24.04, 64 GB, KVM + libvirt)"]
    direction TB
    subgraph NETS["libvirt networks"]
      M["lab-mgmt 10.10.0.0/24 (NAT)"]
      C["lab-ceph 10.20.0.0/24 (isolated)"]
      P["lab-provider 10.30.0.0/24 (NAT)"]
    end
    subgraph L1["Layer 1: Proxmox VE 9 cluster (3 nested VMs on Debian 13)"]
      PVE1["pve1 10.10.0.11<br/>mon + mgr + OSD"]
      PVE2["pve2 10.10.0.12<br/>mon + mgr + OSD"]
      PVE3["pve3 10.10.0.13<br/>mon + mgr + OSD"]
      CEPH[("Ceph RBD pool vm-pool<br/>size 3, min_size 2")]
    end
  end
  subgraph L2["Layer 2: VMs created by Terraform (disks on Ceph)"]
    KOLLA["kolla 10.10.0.50<br/>OpenStack all-in-one"]
    MON["monitor 10.10.0.60<br/>Prometheus, Alertmanager, Grafana"]
  end
  subgraph L3["Layer 3: OpenStack workloads"]
    VM["demo-vm (CirrOS)<br/>floating IP 10.30.0.1xx"]
  end
  PVE1 --- CEPH
  PVE2 --- CEPH
  PVE3 --- CEPH
  CEPH --> KOLLA
  CEPH --> MON
  KOLLA --> VM
  MON -. scrapes .-> PVE1
  MON -. scrapes .-> KOLLA
```

## Networks

| Network | CIDR | Host side | Inside Proxmox | Used for |
|---|---|---|---|---|
| lab-mgmt | 10.10.0.0/24 | virbr-mgmt, 10.10.0.1, NAT to internet | `vmbr0` | Proxmox UI/API, corosync, SSH, VM management, OpenStack APIs |
| lab-ceph | 10.20.0.0/24 | virbr-ceph, no host IP, isolated | `vmbr2` | Ceph public and cluster traffic; the OpenStack VM joins it to reach Ceph |
| lab-provider | 10.30.0.0/24 | virbr-prov, 10.30.0.1, NAT | `vmbr1` (no IP) | OpenStack external network; floating IPs 10.30.0.100-200 |

MAC addresses are fixed (`52:54:00:{10,20,30}:00:1N` for node N) so Ansible can
find each NIC by MAC instead of guessing interface names.

Inside the Terraform VMs the NIC order is fixed: `ens18` management,
`ens19` Ceph, `ens20` provider. Kolla uses `ens18` as `network_interface` and
`ens20` as `neutron_external_interface`.

## Memory budget (64 GB host)

| Component | RAM |
|---|---|
| pve1 (hosts the 16 GB OpenStack VM) | 26 GB |
| pve2 (hosts the 4 GB monitoring VM) | 14 GB |
| pve3 | 10 GB |
| Lab host OS, libvirt, page cache | about 14 GB |

Each Proxmox node also runs a Ceph monitor, manager and one OSD. OSD memory is
capped at 2 GB (`ceph_osd_memory_target_bytes`).

## Storage

Each Proxmox node has a 64 GB OS disk and a 120 GB OSD disk (both thin qcow2
files on the host). Three OSDs give 360 GB raw, about 120 GB usable with three
replicas. Terraform VM disks and cloud-init drives live in the `vm-pool` RBD pool,
so a VM's disk survives the loss of any one node.

## Build flow

```mermaid
flowchart LR
  A[make preflight] --> B[make host] --> C[make proxmox] --> D[make ceph]
  D --> E[make api] --> F[make vms] --> G[make openstack] --> H[make monitoring] --> I[make verify]
  I --> J[make chaos]
```

| Step | Tool | What it does |
|---|---|---|
| host | Ansible (`lab_host`) | Installs KVM/libvirt, creates 3 networks, builds cloud-init seeds, boots 3 Debian 13 VMs |
| proxmox | Ansible (`pve_install`, `pve_network`, `pve_cluster`) | Installs Proxmox VE 9 on Debian, writes bridges, forms the cluster |
| ceph | Ansible (`pve_ceph`) | `pveceph` install, 3 monitors, 3 managers, 3 OSDs, replicated pool registered as storage |
| api | Ansible (`pve_api`) | Least-privilege API users and tokens; renders Terraform variables from the inventory |
| vms | Terraform (`bpg/proxmox`) | Downloads the Ubuntu 24.04 cloud image, creates the OpenStack and monitoring VMs on Ceph |
| openstack | Ansible (`kolla_aio`, `openstack_init`) | Kolla-Ansible all-in-one, then networks, router, image, flavor and a test instance |
| monitoring | Ansible (`monitoring`) | Prometheus, Alertmanager, Grafana, Proxmox and blackbox exporters in Docker Compose |
