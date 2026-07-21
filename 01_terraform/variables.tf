variable "proxmox_api_url" {
  description = "Proxmox API endpoint, e.g. https://192.168.10.50:8006/api2/json"
  type        = string
}

variable "proxmox_api_token_id" {
  description = "Proxmox API token ID, format user@realm!tokenname"
  type        = string
  sensitive   = true
}

variable "proxmox_api_token_secret" {
  description = "Proxmox API token secret"
  type        = string
  sensitive   = true
}

variable "proxmox_insecure" {
  description = "Skip TLS certificate verification for the Proxmox API (for self-signed certs in a homelab)"
  type        = bool
  default     = true
}

variable "proxmox_ssh_username" {
  description = "SSH username for the Proxmox node, used by the provider for operations not exposed via the API (e.g. importing a disk from a downloaded image)"
  type        = string
  default     = "root"
}

variable "proxmox_ssh_password" {
  description = "SSH password for the Proxmox node (see proxmox_ssh_username)"
  type        = string
  sensitive   = true
}

variable "hp2_proxmox_api_url" {
  description = "Proxmox API endpoint for the HP2 host, e.g. https://192.168.10.40:8006/api2/json"
  type        = string
}

variable "hp2_proxmox_api_token_id" {
  description = "Proxmox API token ID for HP2, format user@realm!tokenname"
  type        = string
  sensitive   = true
}

variable "hp2_proxmox_api_token_secret" {
  description = "Proxmox API token secret for HP2"
  type        = string
  sensitive   = true
}

variable "hp2_proxmox_node" {
  description = "Name of the HP2 Proxmox node (Datacenter -> node name in the UI)"
  type        = string
  default     = "HP2"
}

variable "hp2_proxmox_ssh_password" {
  description = "SSH password for the HP2 Proxmox node (username: proxmox_ssh_username)"
  type        = string
  sensitive   = true
}

variable "hp3_enabled" {
  description = "Whether the HP3 VMs (currently just Proxmox Backup Server) are active. HP3 doesn't have Proxmox VE installed yet (still running the old bare-metal GitLab) -- keep this false until it's been rebuilt and hp3_proxmox_* is filled in with real values, otherwise plan/apply for HP1/HP2 would also try to reach the not-yet-existing HP3 API."
  type        = bool
  default     = false
}

variable "hp3_proxmox_api_url" {
  description = "Proxmox API endpoint for the HP3 host, e.g. https://192.168.10.50:8006/api2/json. Placeholder default only satisfies provider schema validation (non-empty) while hp3_enabled = false -- never actually used until then."
  type        = string
  default     = "https://192.168.10.50:8006/api2/json"
}

variable "hp3_proxmox_api_token_id" {
  description = "Proxmox API token ID for HP3, format user@realm!tokenname. Placeholder default, see hp3_proxmox_api_url."
  type        = string
  default     = "root@pam!placeholder"
  sensitive   = true
}

variable "hp3_proxmox_api_token_secret" {
  description = "Proxmox API token secret for HP3. Placeholder default, see hp3_proxmox_api_url."
  type        = string
  default     = "placeholder"
  sensitive   = true
}

variable "hp3_proxmox_node" {
  description = "Name of the HP3 Proxmox node (Datacenter -> node name in the UI)"
  type        = string
  default     = "HP3"
}

variable "hp3_proxmox_ssh_password" {
  description = "SSH password for the HP3 Proxmox node (username: proxmox_ssh_username). Placeholder default, see hp3_proxmox_api_url."
  type        = string
  default     = "placeholder"
  sensitive   = true
}

variable "hp3_datastore_id" {
  description = "Storage ID on HP3 used for VM disks and cloud-init data (the RAID5/raidz1 ZFS pool). Named 'data-hp3', not 'data' -- HP1/HP2/HP3 are now clustered (see homelab cluster docs), and storage IDs must be unique cluster-wide, so each host's otherwise-identically-named 'data' storage got a per-host suffix."
  type        = string
  default     = "data-hp3"
}

variable "hp3_image_datastore_id" {
  description = "Storage ID on HP3 the cloud image/snippets are uploaded to. HP3's 'data-hp3' is a zfspool (content: images,rootdir only) -- it can't hold ISOs/snippets, so those go on HP3's 'local' (dir storage, content vztmpl,iso,backup,snippets)."
  type        = string
  default     = "local"
}

variable "hp2_datastore_id" {
  description = "Storage ID on HP2 used for VM disks, the cloud image, and cloud-init snippets. Named 'data-hp2', not 'data' -- see hp3_datastore_id for why."
  type        = string
  default     = "data-hp2"
}

variable "proxmox_node" {
  description = "Name of the Proxmox node (Datacenter -> node name in the UI)"
  type        = string
  default     = "HP1"
}

variable "vm_datastore_id" {
  description = "Storage ID used for VM disks and cloud-init data (e.g. local-lvm, local-zfs, data)"
  type        = string
  default     = "data"
}

variable "image_datastore_id" {
  description = "Storage ID the Ubuntu cloud image is downloaded to (must support files of type 'iso'/images, e.g. local)"
  type        = string
  default     = "data"
}

variable "network_bridge" {
  description = "Proxmox network bridge used by all VMs"
  type        = string
  default     = "vmbr0"
}

variable "vlan_tag" {
  description = "Optional VLAN tag for the network interface (null = no tagging)"
  type        = number
  default     = null
}

variable "network_gateway" {
  description = "Default gateway in the 192.168.10.0/24 network"
  type        = string
  default     = "192.168.10.1"
}

variable "network_prefix" {
  description = "CIDR prefix length for the static IPs"
  type        = number
  default     = 24
}

variable "dns_servers" {
  description = "DNS servers passed to the VMs via cloud-init (bootstrap, until HP1-dc01 takes over)"
  type        = list(string)
  default     = ["192.168.10.1"]
}

variable "vm_username" {
  description = "Initial username created on all VMs via cloud-init"
  type        = string
  default     = "ubuntu"
}

variable "vm_password" {
  description = "Password for vm_username, set via cloud-init on all Linux VMs -- SSH keys are still the primary login, this only enables local console (VNC/noVNC) access from the Proxmox UI, where key-based auth isn't possible."
  type        = string
  sensitive   = true
}

variable "ssh_public_keys" {
  description = "List of SSH public keys added to the initial user via cloud-init"
  type        = list(string)
}

variable "ubuntu_cloud_image_url" {
  description = "URL of the Ubuntu Server cloud image (qcow2) used as the base for all VMs"
  type        = string
  default     = "https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.img"
}

variable "qemu_agent_enabled" {
  description = "Enable the QEMU guest agent in the VMs (already installed in the cloud image)"
  type        = bool
  default     = true
}

variable "vm_started" {
  description = "Start the VMs automatically after creation"
  type        = bool
  default     = true
}

variable "vm_on_boot" {
  description = "Start the VMs automatically whenever the Proxmox node reboots"
  type        = bool
  default     = true
}
