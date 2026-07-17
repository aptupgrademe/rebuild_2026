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
