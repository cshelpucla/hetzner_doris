variable "hcloud_token" {
  description = "Hetzner Cloud API Token"
  type        = string
  sensitive   = true
}

variable "ssh_public_key_path" {
  description = "Path to SSH public key for passwordless access"
  type        = string
  default     = "./id_rsa.pub"
}

variable "ssh_private_key_path" {
  description = "Path to SSH private key for provisioning"
  type        = string
  default     = "./id_rsa"
}

variable "location" {
  description = "Hetzner Cloud location"
  type        = string
  default     = "nbg1"
}

variable "master_server_type" {
  description = "Server type for Kubernetes master node"
  type        = string
  default     = "cpx31" # 4 vCPU, 8 GB RAM
}

variable "worker_server_type" {
  description = "Server type for Kubernetes worker nodes"
  type        = string
  default     = "cpx41" # 8 vCPU, 16 GB RAM (recommended for Doris)
}

variable "worker_count" {
  description = "Number of worker nodes"
  type        = number
  default     = 3
}

variable "enable_load_balancer" {
  description = "Whether to provision a Hetzner Load Balancer for public Doris access"
  type        = bool
  default     = true
}

variable "load_balancer_type" {
  description = "Hetzner Load Balancer type (lb11, lb21, etc.)"
  type        = string
  default     = "lb11"
}

variable "fe_replicas" {
  description = "Number of Doris Frontend replicas"
  type        = number
  default     = 2
}

variable "be_replicas" {
  description = "Number of Doris Backend replicas"
  type        = number
  default     = 3
}

variable "doris_chart_version" {
  description = "Helm chart version for Apache Doris"
  type        = string
  default     = "25.7.0"
}

variable "doris_operator_chart_version" {
  description = "Helm chart version for the Doris operator"
  type        = string
  default     = "25.7.0"
}

variable "k8s_version" {
  description = "Kubernetes version to install"
  type        = string
  default     = "1.28.0"
}
