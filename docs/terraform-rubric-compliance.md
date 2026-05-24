# IaC rubric compliance (single Terraform root module)

Assignment requirement: **one Terraform root module** covering VMs, networks, Kubernetes, load balancers, and databases. This repo implements that in **`terraform/`** (Proxmox homelab mapping below).

## Rubric → Terraform mapping

| Rubric bullet | AWS-style term | This project (`terraform/`) | Default on brownfield |
|---------------|----------------|----------------------------|------------------------|
| VM / container environment | EC2 / instances | `vms.tf`, `lxc.tf` — `proxmox_virtual_environment_vm`, optional LXC | **On** (`manage_vms`, import existing) |
| Networks (VPC, subnets) | VPC, subnets | `network.tf` — `cluster_lan_cidr`, bridge `vmbr1`, optional `proxmox_virtual_environment_network_linux_bridge` | **Documented**; bridge create **off** |
| Security groups | Security groups | `security_groups.tf` — `proxmox_virtual_environment_firewall_rules` | **Off** (`manage_firewall_rules = false`) |
| Kubernetes cluster | EKS | `vms.tf` (nodes) + `k3s_cluster.tf` (optional bootstrap) + `modules/kubernetes_platform` (in-cluster apps) | VMs **on**; bootstrap **off** |
| Load balancers | ALB / NLB | `modules/kubernetes_platform/loadbalancer.tf` — `helm_release.ingress_nginx` | **Off** until `manage_kubernetes_platform = true` |
| Databases | RDS | `vms.tf` — `k8s-worker-mariadb` VM + optional `modules/kubernetes_platform/database.tf` — Bitnami MariaDB Helm | VM **on**; Helm DB **off** |

Public edge traffic (Proxmox DNAT `51.158.200.91` → VMs) is **host networking** documented in [proxmox-nat.md](proxmox-nat.md); it complements the in-cluster ingress controller.

## Root module layout

```text
terraform/                          # single root module
├── versions.tf                     # proxmox, null (+ providers in child module)
├── providers.tf
├── variables.tf
├── locals.tf
├── vms.tf                          # VMs (k8s nodes)
├── lxc.tf                          # optional containers
├── network.tf                      # VPC/subnet locals + optional bridge
├── security_groups.tf              # Proxmox firewall
├── k3s_cluster.tf                  # optional k3s install
├── kubernetes_platform.tf          # module call (Helm LB + DB)
├── outputs.tf
└── modules/kubernetes_platform/    # still part of one root (not a second stack)
    ├── loadbalancer.tf
    ├── database.tf
    └── namespaces.tf
```

Helm/Kubernetes providers live **only** in the child module so `terraform plan` works without a cluster when `manage_kubernetes_platform = false`.

## Can I mark the rubric item done?

| Situation | Mark done? |
|-----------|------------|
| **Before** this layout (only `vms.tf`) | **No** — missing LB/DB/k8s/network in `.tf` |
| **After** pull containing this module, with submission text + `terraform validate` | **Yes** — all bullets exist in one root module |
| **Without** enabling platform flags on a live cluster | **Yes for documentation/code**; state may only show VMs until you opt in |

## Greenfield demo (all layers in one apply)

On **terraform-runner** with API token and a **new** empty cluster:

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars
# Set proxmox_*, template_vm_id, manage_kubernetes_platform, kubeconfig_path, passwords

terraform init
terraform plan
# Expect: VMs + (optional) bridge/firewall + Helm ingress + optional MariaDB
```

Example tfvars fragment:

```hcl
manage_vms                   = true
manage_kubernetes_platform   = true
kubeconfig_path              = "/home/vm/.kube/config"   # after k3s is up
deploy_in_cluster_mariadb    = true
mariadb_auth_root_password   = "..."   # TF_VAR_ or tfvars (gitignored)
mariadb_auth_password        = "..."
```

## Brownfield (this cluster today)

Do **not** enable `manage_k3s_bootstrap` or `manage_firewall_rules` on a running system without import/plan review.

Safe checklist for submission:

```bash
cd terraform
terraform init
terraform validate
terraform plan   # expect 0 to add when only VMs imported and platform flags false
```

Point markers to:

- `docs/terraform-rubric-compliance.md` (this file)
- `terraform/` tree above
- [terraform.md](terraform.md) for operations

WordPress/Argo/Grafana remain in `helm/` and `k8s/` as **application** IaC; the rubric infrastructure layer is **`terraform/`**.
