# Cluster Networking Setup

This document describes the static IP networking plan for all virtual machines in the Kubernetes cluster.

## Proxmox Node
- **Bridge vmbr0**: Public interface, external IP `51.158.200.91/24`
- **Bridge vmbr1**: Private LAN, gateway `192.168.100.1/24`

## VM Networking Plan

| VM Name     | VM ID | Interface | Static IP        | Gateway        | DNS Servers      | Bridge |
|-------------|-------|-----------|------------------|----------------|------------------|--------|
| k8s-master  | 101   | ens18     | 192.168.100.10/24| 192.168.100.1  | 8.8.8.8, 1.1.1.1 | vmbr1  |
| k8s-worker1 | 102   | ens18     | 192.168.100.11/24| 192.168.100.1  | 8.8.8.8, 1.1.1.1 | vmbr1  |
| cicd        | 103   | ens18     | 192.168.100.20/24| 192.168.100.1  | 8.8.8.8, 1.1.1.1 | vmbr1  |
| monitoring  | 104   | ens18     | 192.168.100.30/24| 192.168.100.1  | 8.8.8.8, 1.1.1.1 | vmbr1  |

## Netplan Configuration Example
Each VM uses Ubuntu Server with netplan. Example for k8s-master:

```yaml
network:
  version: 2
  ethernets:
    ens18:
      addresses:
        - 192.168.100.10/24
      routes:
        - to: default
          via: 192.168.100.1
      nameservers:
        addresses:
          - 8.8.8.8
          - 1.1.1.1
```

Replace the IP address for each VM with the one in the table above.

# Guest Agent
To allow Proxmox to display VM IPs in the web interface, install and enable the QEMU Guest Agent inside each VM:

```sudo apt update
sudo apt install qemu-guest-agent -y
sudo systemctl enable qemu-guest-agent
sudo systemctl start qemu-guest-agent
```

This setup ensures consistent static IPs across the cluster, reliable DNS resolution, and visibility of VM IPs in the Proxmox interface.
