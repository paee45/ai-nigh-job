variable "server_ip" {
  description = "IP of the target server. Use 127.0.0.1 for local Docker, real IP for EC2."
  type        = string
}

variable "ssh_port" {
  description = "SSH port. 2222 for local Docker container, 22 for EC2."
  type        = number
  default     = 2222
}

variable "ssh_user" {
  description = "SSH login user. k3s-user for Docker, ec2-user for Amazon Linux EC2."
  type        = string
  default     = "k3s-user"
}

variable "ssh_private_key_path" {
  description = "Path to SSH private key on your local machine."
  type        = string
  default     = "../ssh_keys/id_ed25519"
}

# ── Bastion (optional — only needed for EC2 in a private subnet) ─────────────
variable "use_bastion" {
  description = "Set to true when the target server is behind a bastion/jump host."
  type        = bool
  default     = false
}

variable "bastion_host" {
  description = "Public IP or hostname of the bastion. Used only when use_bastion = true."
  type        = string
  default     = ""
}

variable "bastion_user" {
  description = "SSH user for the bastion host."
  type        = string
  default     = "ec2-user"
}

variable "bastion_private_key_path" {
  description = "Path to SSH private key for the bastion. Used only when use_bastion = true."
  type        = string
  default     = ""
}

# ── Kubeconfig ────────────────────────────────────────────────────────────────
variable "kubeconfig_local_path" {
  description = "Where to write the kubeconfig on your local machine."
  type        = string
  default     = "~/.kube/config-tempo"
}


# ── Cluster identity ─────────────────────────────────────────────────────────
variable "cluster_name" {
  description = "Name written into the kubeconfig context/cluster/user. Becomes the kubectl context name."
  type        = string
  default     = "tempo"
}

# ── Force re-run trigger ──────────────────────────────────────────────────────
variable "force_bootstrap" {
  description = "Change this value to force bootstrap to re-run (e.g. set to a timestamp)."
  type        = string
  default     = ""
}
