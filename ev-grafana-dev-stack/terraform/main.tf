terraform {
  required_version = ">= 1.5"
  required_providers {
    null = {
      source  = "hashicorp/null"
      version = "~> 3.0"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

# ── SSH connection block — reused by all null_resources ──────────────────────
locals {
  ssh_connection = {
    type        = "ssh"
    host        = var.server_ip
    port        = var.ssh_port
    user        = var.ssh_user
    private_key = file(pathexpand(var.ssh_private_key_path))

    # Bastion jump host (only active when use_bastion = true)
    bastion_host        = var.use_bastion ? var.bastion_host : null
    bastion_user        = var.use_bastion ? var.bastion_user : null
    bastion_private_key = var.use_bastion && var.bastion_private_key_path != "" ? file(pathexpand(var.bastion_private_key_path)) : null
  }
}

# ── Step 1: Bootstrap k3s + Helm on the server ──────────────────────────────
# Mirrors terraform/loki-bootstrap/main.tf null_resource pattern
resource "null_resource" "bootstrap" {
  triggers = {
    force = var.force_bootstrap
  }

  connection {
    type        = local.ssh_connection.type
    host        = local.ssh_connection.host
    port        = local.ssh_connection.port
    user        = local.ssh_connection.user
    private_key = local.ssh_connection.private_key

    bastion_host        = local.ssh_connection.bastion_host
    bastion_user        = local.ssh_connection.bastion_user
    bastion_private_key = local.ssh_connection.bastion_private_key
  }

  # Upload bootstrap script
  provisioner "file" {
    source      = "${path.module}/../scripts/bootstrap.sh"
    destination = "/tmp/bootstrap.sh"
  }

  # Run it
  provisioner "remote-exec" {
    inline = [
      "chmod +x /tmp/bootstrap.sh",
      "sudo /tmp/bootstrap.sh",
    ]
  }
}

# ── Step 2: Pull kubeconfig to local machine ─────────────────────────────────
resource "null_resource" "kubeconfig" {
  depends_on = [null_resource.bootstrap]

  triggers = {
    bootstrap_id = null_resource.bootstrap.id
  }

  connection {
    type        = local.ssh_connection.type
    host        = local.ssh_connection.host
    port        = local.ssh_connection.port
    user        = local.ssh_connection.user
    private_key = local.ssh_connection.private_key

    bastion_host        = local.ssh_connection.bastion_host
    bastion_user        = local.ssh_connection.bastion_user
    bastion_private_key = local.ssh_connection.bastion_private_key
  }

  # Rewrite the in-cluster 127.0.0.1 address to the actual server IP
  provisioner "remote-exec" {
    inline = [
      "sudo cp /etc/rancher/k3s/k3s.yaml /tmp/kubeconfig-tempo",
      "sudo chown ${var.ssh_user}:${var.ssh_user} /tmp/kubeconfig-tempo",
      "sed -i 's|https://127.0.0.1:6443|https://${var.server_ip}:6443|g' /tmp/kubeconfig-tempo",
    ]
  }

  # SCP the kubeconfig down to localhost (with optional bastion ProxyJump)
  provisioner "local-exec" {
    command = <<-EOT
      mkdir -p "$(dirname ${pathexpand(var.kubeconfig_local_path)})"
      %{if var.use_bastion~}
      scp -o StrictHostKeyChecking=no \
          -o UserKnownHostsFile=/dev/null \
          -i ${pathexpand(var.ssh_private_key_path)} \
          -J ${var.bastion_user}@${var.bastion_host} \
          ${var.ssh_user}@${var.server_ip}:/tmp/kubeconfig-tempo \
          ${pathexpand(var.kubeconfig_local_path)}
      %{else~}
      scp -o StrictHostKeyChecking=no \
          -o UserKnownHostsFile=/dev/null \
          -i ${pathexpand(var.ssh_private_key_path)} \
          -P ${var.ssh_port} \
          ${var.ssh_user}@${var.server_ip}:/tmp/kubeconfig-tempo \
          ${pathexpand(var.kubeconfig_local_path)}
      %{endif~}
      chmod 600 ${pathexpand(var.kubeconfig_local_path)}
      # Rename context/cluster/user from "default" to the cluster name
      sed -i.bak \
        -e 's/name: default/name: ${var.cluster_name}/g' \
        -e 's/cluster: default/cluster: ${var.cluster_name}/g' \
        -e 's/user: default/user: ${var.cluster_name}/g' \
        -e 's/current-context: default/current-context: ${var.cluster_name}/g' \
        ${pathexpand(var.kubeconfig_local_path)} && \
        rm -f ${pathexpand(var.kubeconfig_local_path)}.bak
      echo "Kubeconfig written to ${pathexpand(var.kubeconfig_local_path)} (context: ${var.cluster_name})"
    EOT
  }
}

# ── Helm releases are managed by ArgoCD ─────────────────────────────────────
# See ../argocd/ for Application manifests (minio + tempo).
