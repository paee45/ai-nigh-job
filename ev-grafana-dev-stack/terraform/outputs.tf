output "kubeconfig_path" {
  description = "Path to the kubeconfig file on your local machine."
  value       = pathexpand(var.kubeconfig_local_path)
}

output "kubectl_ssh_cmd" {
  description = "kubectl via SSH — no local kubeconfig needed."
  value       = "ssh ${var.ssh_user}@${var.server_ip} 'sudo KUBECONFIG=/etc/rancher/k3s/k3s.yaml kubectl get pods -A'"
}

# Reference values for ArgoCD Application manifests / Grafana datasource config
output "tempo_otlp_grpc" {
  description = "OTLP gRPC endpoint (NodePort on server)."
  value       = "${var.server_ip}:4317"
}

output "tempo_otlp_http" {
  description = "OTLP HTTP endpoint (NodePort on server)."
  value       = "http://${var.server_ip}:4318"
}

output "tempo_query_url" {
  description = "Tempo query-frontend HTTP endpoint (for Grafana datasource)."
  value       = "http://${var.server_ip}:3200"
}

output "minio_endpoint" {
  description = "MinIO in-cluster S3 endpoint (used internally by Tempo)."
  value       = "http://minio.minio.svc.cluster.local:9000"
}
