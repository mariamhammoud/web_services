# Proxmox API token for Terraform

Create a dedicated API token for Terraform on the Proxmox host (**sd-178529**). The secret is shown **once** — store it in `terraform/terraform.tfvars` (gitignored), not in git.

## Option A — Script on the Proxmox host (recommended)

As **root** on **sd-178529**:

```bash
cd ~/web_services
git pull origin dev
bash scripts/proxmox-create-terraform-api-token.sh
```

The script prints the token and writes it to `/root/terraform-proxmox-api-token.env` (mode `600`).

Copy into `terraform/terraform.tfvars` on **terraform-runner** (`192.168.100.40`):

```hcl
proxmox_endpoint     = "https://192.168.100.1:8006"
proxmox_node_name    = "sd-178529"
proxmox_insecure_tls = true
proxmox_api_token    = "terraform@pve!terraform=YOUR-SECRET-HERE"
template_vm_id       = 100
datastore_id         = "bigstore"
```

Test from terraform-runner:

```bash
curl -sk -H "Authorization: PVEAPIToken=terraform@pve!terraform=YOUR-SECRET" \
  https://192.168.100.1:8006/api2/json/version
```

## Option B — Proxmox web UI

1. **Datacenter** → **Permissions** → **Users** → **Add**
   - User name: `terraform`
   - Realm: `Proxmox VE authentication server` (`pve`)
   - Password: strong (used only if you log in as this user; Terraform uses the token)

2. **Permissions** → **Add** → **Permission**
   - Path: `/`
   - User: `terraform@pve`
   - Role: `PVEVMAdmin` (or a custom role with `VM.Allocate`, `VM.Config`, `Datastore.AllocateSpace`, `Datastore.Allocate`, `VM.Clone`)

3. **Permissions** → **API Tokens** → **Add**
   - User: `terraform@pve`
   - Token ID: `terraform`
   - Privilege separation: **enabled** (recommended)
   - Then **Add** permission for the token: Path `/`, Token `terraform@pve!terraform`, Role `PVEVMAdmin`

4. Copy the secret immediately (shown only once).

Token format for Terraform:

```text
terraform@pve!terraform=<uuid-secret>
```

## Least privilege (optional later)

Instead of `PVEVMAdmin` on `/`, create a custom role with only what Terraform needs on path `/` or `/nodes/sd-178529`. Start with `PVEVMAdmin` for import/plan, then tighten after everything works.

## Rotate or revoke

```bash
pveum user token remove terraform@pve terraform
bash scripts/proxmox-create-terraform-api-token.sh
```

Update `terraform.tfvars` on terraform-runner with the new secret.
