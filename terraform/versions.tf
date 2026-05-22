terraform {
  required_version = ">= 1.5.0"

  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.80"
    }
  }

  # Local state by default. For a team runner VM, switch to remote backend (S3, GitLab, etc.).
  backend "local" {
    path = "terraform.tfstate"
  }
}
