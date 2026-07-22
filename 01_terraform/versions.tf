terraform {
  required_version = ">= 1.7.0"

  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = ">= 0.60.0"
    }
  }

  # State lives in GitLab's built-in Terraform state backend (project
  # rebuild_2026, id 2) instead of a local file, so it survives HP1-seed01
  # going away and supports locking against concurrent applies. Backend
  # blocks can't reference variables, so the credentials (username/password)
  # come from backend.hcl (gitignored, real values) at `terraform init`
  # time -- see backend.hcl.example and 01_terraform/README.md.
  backend "http" {
    address        = "http://192.168.10.32/api/v4/projects/2/terraform/state/rebuild-2026"
    lock_address   = "http://192.168.10.32/api/v4/projects/2/terraform/state/rebuild-2026/lock"
    unlock_address = "http://192.168.10.32/api/v4/projects/2/terraform/state/rebuild-2026/lock"
    lock_method    = "POST"
    unlock_method  = "DELETE"
    retry_wait_min = 5
  }
}

provider "proxmox" {
  endpoint  = var.proxmox_api_url
  api_token = "${var.proxmox_api_token_id}=${var.proxmox_api_token_secret}"
  insecure  = var.proxmox_insecure

  ssh {
    username = var.proxmox_ssh_username
    password = var.proxmox_ssh_password
  }
}

provider "proxmox" {
  alias     = "hp2"
  endpoint  = var.hp2_proxmox_api_url
  api_token = "${var.hp2_proxmox_api_token_id}=${var.hp2_proxmox_api_token_secret}"
  insecure  = var.proxmox_insecure

  ssh {
    username = var.proxmox_ssh_username
    password = var.hp2_proxmox_ssh_password
  }
}

# Inert until hp3_enabled = true and hp3_proxmox_* is filled in -- HP3 is
# still running the old bare-metal GitLab, not Proxmox VE yet.
provider "proxmox" {
  alias     = "hp3"
  endpoint  = var.hp3_proxmox_api_url
  api_token = "${var.hp3_proxmox_api_token_id}=${var.hp3_proxmox_api_token_secret}"
  insecure  = var.proxmox_insecure

  ssh {
    username = var.proxmox_ssh_username
    password = var.hp3_proxmox_ssh_password
  }
}
