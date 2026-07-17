terraform {
  required_version = ">= 1.7.0"

  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = ">= 0.60.0"
    }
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
