output "master_ip" {
  description = "Public IP of Kubernetes master node"
  value       = hcloud_server.k8s_master.ipv4_address
}

output "master_private_ip" {
  description = "Private IP of Kubernetes master node"
  value       = [for net in hcloud_server.k8s_master.network : net.ip][0]
}

output "worker_ips" {
  description = "Public IPs of Kubernetes worker nodes"
  value       = hcloud_server.k8s_worker[*].ipv4_address
}

output "worker_private_ips" {
  description = "Private IPs of Kubernetes worker nodes"
  value       = [for worker in hcloud_server.k8s_worker : [for net in worker.network : net.ip][0]]
}

output "ssh_command_master" {
  description = "SSH command to connect to master node"
  value       = "ssh -i ${var.ssh_private_key_path} cluster@${hcloud_server.k8s_master.ipv4_address}"
}

output "ssh_command_workers" {
  description = "SSH commands to connect to worker nodes"
  value       = [for idx, worker in hcloud_server.k8s_worker : "ssh -i ${var.ssh_private_key_path} cluster@${worker.ipv4_address}"]
}

output "kubeconfig_command" {
  description = "Command to set kubeconfig"
  value       = "export KUBECONFIG=${path.module}/kubeconfig"
}

output "doris_access_info" {
  description = "Information on how to access Apache Doris"
  value       = <<-EOT
    Apache Doris has been installed in the 'doris' namespace.
    
    To access Doris:
    1. Set kubeconfig: export KUBECONFIG=${path.module}/kubeconfig
    2. Check Doris pods: kubectl get pods -n doris
    3. Port-forward FE service (see kubectl get svc -n doris for names):
       kubectl port-forward -n doris svc/<fe-service-name> 9030:9030
    4. Connect to Doris: mysql -h 127.0.0.1 -P 9030 -u root
    
    Doris Web UI: kubectl port-forward -n doris svc/<fe-service-name> 8030:8030
    Then access: http://localhost:8030

    Hetzner Load Balancer (if enabled):
    5. Fetch public IP: terraform output -raw doris_load_balancer_ip
    6. MySQL endpoint: mysql -h <public-ip> -P 9030 -u root -p
    7. Web UI: http://<public-ip>:8030
  EOT
}

output "doris_fe_replicas" {
  description = "Configured Doris FE replica count"
  value       = var.fe_replicas
}

output "doris_be_replicas" {
  description = "Configured Doris BE replica count"
  value       = var.be_replicas
}

output "doris_load_balancer_ip" {
  description = "Public IPv4 address for Doris access via Hetzner Load Balancer"
  value       = var.enable_load_balancer ? try(hcloud_load_balancer.doris[0].ipv4, "") : ""
}

output "doris_fe_public_mysql_node_port" {
  description = "NodePort serving Doris FE MySQL traffic"
  value       = local.fe_mysql_node_port
}

output "doris_fe_public_http_node_port" {
  description = "NodePort serving Doris FE HTTP traffic"
  value       = local.fe_http_node_port
}

output "cluster_info" {
  description = "Cluster information"
  value       = <<-EOT
    Kubernetes Cluster Information (K3s):
    ==============================
    Master Node: ${hcloud_server.k8s_master.ipv4_address}
    Worker Nodes: ${join(", ", hcloud_server.k8s_worker[*].ipv4_address)}
    
    SSH Access (passwordless with user 'cluster'):
    Master: ssh -i ${var.ssh_private_key_path} cluster@${hcloud_server.k8s_master.ipv4_address}
    
    Kubeconfig: ${path.module}/kubeconfig
    
    Network: 10.0.0.0/16
    K3s lightweight Kubernetes distribution
  EOT
}
