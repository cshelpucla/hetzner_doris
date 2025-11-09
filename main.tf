terraform {
  required_providers {
    hcloud = {
      source  = "hetznercloud/hcloud"
      version = "~> 1.45"
    }
    null = {
      source  = "hashicorp/null"
      version = "~> 3.2"
    }
  }
}

provider "hcloud" {
  token = var.hcloud_token
}

locals {
  fe_mysql_node_port = 32030
  fe_http_node_port  = 32031
  doris_values       = yamldecode(file("${path.module}/doris-values.yaml"))
  doris_fe_image     = "${try(local.doris_values.feSpec.image.repository, "apache/doris")}:${try(local.doris_values.feSpec.image.tag, "latest")}"
  doris_be_image     = "${try(local.doris_values.beSpec.image.repository, "apache/doris")}:${try(local.doris_values.beSpec.image.tag, "latest")}"
  doris_image_list   = distinct([local.doris_fe_image, local.doris_be_image])
  doris_image_args   = join(" ", local.doris_image_list)
}

# SSH Key for passwordless access
resource "hcloud_ssh_key" "k8s_ssh_key" {
  name       = "k8s-cluster-key"
  public_key = file(var.ssh_public_key_path)
}

# Network for K8s cluster
resource "hcloud_network" "k8s_network" {
  name     = "k8s-network"
  ip_range = "10.0.0.0/16"
}

resource "hcloud_network_subnet" "k8s_subnet" {
  network_id   = hcloud_network.k8s_network.id
  type         = "cloud"
  network_zone = "eu-central"
  ip_range     = "10.0.1.0/24"
}

# Firewall rules for K8s
resource "hcloud_firewall" "k8s_firewall" {
  name = "k8s-firewall"

  # SSH
  rule {
    direction = "in"
    protocol  = "tcp"
    port      = "22"
    source_ips = [
      "0.0.0.0/0",
      "::/0"
    ]
  }

  # K8s API Server
  rule {
    direction = "in"
    protocol  = "tcp"
    port      = "6443"
    source_ips = [
      "0.0.0.0/0",
      "::/0"
    ]
  }

  # NodePort Services
  rule {
    direction = "in"
    protocol  = "tcp"
    port      = "30000-32767"
    source_ips = [
      "0.0.0.0/0",
      "::/0"
    ]
  }

  # Doris FE Query Port
  rule {
    direction = "in"
    protocol  = "tcp"
    port      = "9030"
    source_ips = [
      "0.0.0.0/0",
      "::/0"
    ]
  }

  # Doris FE HTTP Port
  rule {
    direction = "in"
    protocol  = "tcp"
    port      = "8030"
    source_ips = [
      "0.0.0.0/0",
      "::/0"
    ]
  }

  # Doris BE Heartbeat Port
  rule {
    direction = "in"
    protocol  = "tcp"
    port      = "9050"
    source_ips = [
      "0.0.0.0/0",
      "::/0"
    ]
  }

  # Allow internal cluster communication
  rule {
    direction = "in"
    protocol  = "tcp"
    port      = "any"
    source_ips = [
      "10.0.0.0/16"
    ]
  }

  rule {
    direction = "in"
    protocol  = "udp"
    port      = "any"
    source_ips = [
      "10.0.0.0/16"
    ]
  }

  # Flannel VXLAN overlay traffic
  rule {
    direction = "in"
    protocol  = "udp"
    port      = "8472"
    source_ips = [
      "0.0.0.0/0",
      "::/0"
    ]
  }

  # ICMP
  rule {
    direction = "in"
    protocol  = "icmp"
    source_ips = [
      "0.0.0.0/0",
      "::/0"
    ]
  }
}

# Master Node (Control Plane) - K3s based
resource "hcloud_server" "k8s_master" {
  name        = "k8s-master"
  image       = "ubuntu-22.04"
  server_type = var.master_server_type
  location    = var.location
  ssh_keys    = [hcloud_ssh_key.k8s_ssh_key.id]
  user_data = templatefile("${path.module}/cloud-init-master.yaml", {
    ssh_public_key = file(var.ssh_public_key_path)
  })

  network {
    network_id = hcloud_network.k8s_network.id
    ip         = "10.0.1.10"
  }

  depends_on = [
    hcloud_network_subnet.k8s_subnet
  ]

  public_net {
    ipv4_enabled = true
    ipv6_enabled = false
  }
}

# Worker Nodes - K3s based
resource "hcloud_server" "k8s_worker" {
  count       = var.worker_count
  name        = "k8s-worker-${count.index + 1}"
  image       = "ubuntu-22.04"
  server_type = var.worker_server_type
  location    = var.location
  ssh_keys    = [hcloud_ssh_key.k8s_ssh_key.id]
  user_data = templatefile("${path.module}/cloud-init-worker.yaml", {
    ssh_public_key          = file(var.ssh_public_key_path)
    ssh_private_key_content = indent(6, trimspace(file(var.ssh_private_key_path)))
  })

  network {
    network_id = hcloud_network.k8s_network.id
    ip         = "10.0.1.${20 + count.index}"
  }

  depends_on = [
    hcloud_network_subnet.k8s_subnet,
    hcloud_server.k8s_master
  ]

  public_net {
    ipv4_enabled = true
    ipv6_enabled = false
  }
}

resource "hcloud_firewall_attachment" "cluster_firewall" {
  firewall_id = hcloud_firewall.k8s_firewall.id
  server_ids = concat(
    [hcloud_server.k8s_master.id],
    [for worker in hcloud_server.k8s_worker : worker.id]
  )
}

resource "hcloud_load_balancer" "doris" {
  count              = var.enable_load_balancer ? 1 : 0
  name               = "doris-lb"
  load_balancer_type = var.load_balancer_type
  location           = var.location
}

resource "hcloud_load_balancer_network" "doris" {
  count            = var.enable_load_balancer ? 1 : 0
  load_balancer_id = hcloud_load_balancer.doris[0].id
  network_id       = hcloud_network.k8s_network.id
  ip               = cidrhost(hcloud_network_subnet.k8s_subnet.ip_range, 5)
}

resource "hcloud_load_balancer_target" "doris_master" {
  count            = var.enable_load_balancer ? 1 : 0
  load_balancer_id = hcloud_load_balancer.doris[0].id
  type             = "server"
  server_id        = hcloud_server.k8s_master.id
  use_private_ip   = true

  depends_on = [hcloud_load_balancer_network.doris]
}

resource "hcloud_load_balancer_target" "doris_workers" {
  count            = var.enable_load_balancer ? var.worker_count : 0
  load_balancer_id = hcloud_load_balancer.doris[0].id
  type             = "server"
  server_id        = hcloud_server.k8s_worker[count.index].id
  use_private_ip   = true

  depends_on = [hcloud_load_balancer_network.doris]
}

resource "hcloud_load_balancer_service" "doris_mysql" {
  count            = var.enable_load_balancer ? 1 : 0
  load_balancer_id = hcloud_load_balancer.doris[0].id
  protocol         = "tcp"
  listen_port      = 9030
  destination_port = local.fe_mysql_node_port

  health_check {
    protocol = "tcp"
    port     = local.fe_mysql_node_port
    interval = 15
    timeout  = 10
    retries  = 3
  }
}

resource "hcloud_load_balancer_service" "doris_http" {
  count            = var.enable_load_balancer ? 1 : 0
  load_balancer_id = hcloud_load_balancer.doris[0].id
  protocol         = "tcp"
  listen_port      = 8030
  destination_port = local.fe_http_node_port

  health_check {
    protocol = "tcp"
    port     = local.fe_http_node_port
    interval = 15
    timeout  = 10
    retries  = 3
  }
}

# Wait for master node to be ready with K3s
resource "null_resource" "wait_for_master" {
  depends_on = [hcloud_server.k8s_master]

  connection {
    type        = "ssh"
    user        = "root"
    host        = hcloud_server.k8s_master.ipv4_address
    private_key = file(var.ssh_private_key_path)
    timeout     = "10m"
  }

  provisioner "remote-exec" {
    inline = [
      "echo 'Waiting for cloud-init to complete...'",
      "cloud-init status --wait || true",
      "echo 'Cloud-init completed'",
      "echo 'Waiting for K3s master to be ready...'",
      "timeout 600 bash -c 'until [ -f /etc/rancher/k3s/k3s.yaml ]; do echo \"Waiting for K3s...\"; sleep 5; done'",
      "chmod 644 /etc/rancher/k3s/k3s.yaml",
      "export KUBECONFIG=/etc/rancher/k3s/k3s.yaml",
      "timeout 300 bash -c 'until kubectl get nodes | grep -v NotReady | grep Ready; do echo \"Waiting for nodes...\"; sleep 5; done'",
      "echo 'K3s master is ready'"
    ]
  }
}

# Wait for worker nodes to be ready with K3s (they join automatically via cloud-init)
resource "null_resource" "wait_for_workers" {
  count      = var.worker_count
  depends_on = [hcloud_server.k8s_worker, null_resource.wait_for_master]

  connection {
    type        = "ssh"
    user        = "root"
    host        = hcloud_server.k8s_worker[count.index].ipv4_address
    private_key = file(var.ssh_private_key_path)
    timeout     = "10m"
  }

  provisioner "remote-exec" {
    inline = [
      "echo 'Waiting for cloud-init to complete on worker ${count.index + 1}...'",
      "cloud-init status --wait || echo 'Cloud-init status check skipped'",
      "echo 'Cloud-init completed on worker ${count.index + 1}'",
      "echo 'Waiting for K3s worker to be ready (max 10 minutes)...'",
      "for i in {1..120}; do",
      "  if [ -f /root/.k3s-worker-ready ]; then",
      "    echo 'K3s worker ${count.index + 1} is ready!'",
      "    exit 0",
      "  elif [ -f /root/.k3s-worker-failed ]; then",
      "    echo 'K3s worker ${count.index + 1} failed to join'",
      "    cat /root/k3s-status.txt 2>/dev/null || true",
      "    exit 1",
      "  fi",
      "  if [ $((i % 10)) -eq 0 ]; then",
      "    echo \"Still waiting... ($i/120)\"",
      "    systemctl status k3s-agent --no-pager -l | tail -5 || true",
      "  fi",
      "  sleep 5",
      "done",
      "echo 'Timeout waiting for worker ${count.index + 1}'",
      "journalctl -u k3s-agent -n 30 --no-pager || true",
      "exit 1"
    ]
  }
}

# Install Helm on master
resource "null_resource" "install_helm" {
  depends_on = [null_resource.wait_for_workers]

  connection {
    type        = "ssh"
    user        = "root"
    host        = hcloud_server.k8s_master.ipv4_address
    private_key = file(var.ssh_private_key_path)
  }

  provisioner "remote-exec" {
    inline = [
      "curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash",
      "export KUBECONFIG=/etc/rancher/k3s/k3s.yaml",
      "helm version"
    ]
  }
}

# Wait for all nodes to be ready in the cluster
resource "null_resource" "wait_for_cluster" {
  depends_on = [null_resource.wait_for_workers]

  connection {
    type        = "ssh"
    user        = "root"
    host        = hcloud_server.k8s_master.ipv4_address
    private_key = file(var.ssh_private_key_path)
  }

  provisioner "remote-exec" {
    inline = [
      "export KUBECONFIG=/etc/rancher/k3s/k3s.yaml",
      "echo 'Waiting for all nodes to be ready...'",
      "timeout 600 bash -c 'until [ $(kubectl get nodes --no-headers | grep -c Ready) -eq ${var.worker_count + 1} ]; do echo \"Waiting for all nodes...\"; sleep 10; done'",
      "kubectl get nodes",
      "echo 'All nodes are ready!'"
    ]
  }
}

# Label nodes so Doris pods land on workers by default
resource "null_resource" "label_worker_nodes" {
  depends_on = [null_resource.wait_for_cluster]

  connection {
    type        = "ssh"
    user        = "root"
    host        = hcloud_server.k8s_master.ipv4_address
    private_key = file(var.ssh_private_key_path)
  }

  provisioner "remote-exec" {
    inline = [
      "export KUBECONFIG=/etc/rancher/k3s/k3s.yaml",
      "echo 'Labelling Doris worker nodes...'",
      "kubectl get nodes -o name | while read -r node; do node_name=$(basename \"$node\"); if [ \"$node_name\" = \"k8s-master\" ]; then kubectl label node \"$node_name\" doris.apache.org/role=control --overwrite; else kubectl label node \"$node_name\" doris.apache.org/role=compute --overwrite; fi; done"
    ]
  }
}

# Install Doris operator to provide CRDs and controllers
resource "null_resource" "install_doris_operator" {
  depends_on = [null_resource.install_helm, null_resource.wait_for_cluster]

  triggers = {
    chart_version = var.doris_operator_chart_version
  }

  connection {
    type        = "ssh"
    user        = "root"
    host        = hcloud_server.k8s_master.ipv4_address
    private_key = file(var.ssh_private_key_path)
  }

  provisioner "remote-exec" {
    inline = [
      <<-EOT
set -eu
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml

echo 'Adding Apache Doris Helm repository...'
helm repo add doris-repo https://charts.selectdb.com --force-update
helm repo update

echo 'Ensuring doris namespace exists...'
kubectl create namespace doris || true

echo 'Installing Doris operator (version ${var.doris_operator_chart_version})...'
helm upgrade --install doris-operator doris-repo/doris-operator \
  --namespace doris \
  --version ${var.doris_operator_chart_version} \
  --wait --timeout 10m

echo 'Waiting for Doris operator deployment to be ready...'
kubectl rollout status deployment/doris-operator -n doris --timeout=120s || true

echo 'Waiting for DorisCluster CRD to be established...'
kubectl wait --for=condition=Established crd/dorisclusters.doris.selectdb.com --timeout=180s
EOT
    ]
  }
}

# Copy Doris Helm values to master
resource "null_resource" "copy_doris_values" {
  depends_on = [null_resource.install_helm]

  triggers = {
    values_hash = filesha256("${path.module}/doris-values.yaml")
  }

  connection {
    type        = "ssh"
    user        = "root"
    host        = hcloud_server.k8s_master.ipv4_address
    private_key = file(var.ssh_private_key_path)
  }

  provisioner "file" {
    source      = "${path.module}/doris-values.yaml"
    destination = "/root/doris-values.yaml"
  }
}

resource "null_resource" "prepull_doris_images" {
  for_each = merge(
    { master = hcloud_server.k8s_master.ipv4_address },
    { for idx, worker in hcloud_server.k8s_worker : format("worker-%02d", idx + 1) => worker.ipv4_address }
  )

  depends_on = [
    null_resource.wait_for_cluster,
    null_resource.copy_doris_values
  ]

  triggers = {
    host   = each.value
    images = local.doris_image_args
  }

  connection {
    type        = "ssh"
    user        = "root"
    host        = each.value
    private_key = file(var.ssh_private_key_path)
  }

  provisioner "remote-exec" {
    inline = [
      <<-EOT
    set -eu
IMAGES="${local.doris_image_args}"

pull_image() {
  local image="$1"
  echo "Pre-pulling $${image}..."
  if command -v k3s >/dev/null 2>&1; then
    if k3s ctr images pull "$${image}" >/dev/null 2>&1; then
      echo "Pulled $${image} via k3s ctr"
      return 0
    fi
  fi
  if command -v ctr >/dev/null 2>&1; then
    if ctr --namespace k8s.io images pull "$${image}" >/dev/null 2>&1; then
      echo "Pulled $${image} via ctr"
      return 0
    fi
  fi
  if command -v nerdctl >/dev/null 2>&1; then
    if nerdctl --namespace k8s.io pull "$${image}" >/dev/null 2>&1; then
      echo "Pulled $${image} via nerdctl"
      return 0
    fi
  fi
  if command -v crictl >/dev/null 2>&1; then
    if crictl pull "$${image}" >/dev/null 2>&1; then
      echo "Pulled $${image} via crictl"
      return 0
    fi
  fi
  echo "Failed to pre-pull $${image}" >&2
  return 1
}

for image in $${IMAGES}; do
  pull_image "$${image}"
done
      EOT
    ]
  }
}

# Install Apache Doris via Helm
resource "null_resource" "install_doris" {
  depends_on = [
    null_resource.wait_for_cluster,
    null_resource.label_worker_nodes,
    null_resource.copy_doris_values,
    null_resource.install_doris_operator,
    null_resource.prepull_doris_images
  ]

  triggers = {
    fe_replicas   = var.fe_replicas
    be_replicas   = var.be_replicas
    values_hash   = filesha256("${path.module}/doris-values.yaml")
    chart_version = var.doris_chart_version
  }

  connection {
    type        = "ssh"
    user        = "root"
    host        = hcloud_server.k8s_master.ipv4_address
    private_key = file(var.ssh_private_key_path)
  }

  provisioner "remote-exec" {
    inline = [
      <<-EOT
    set -eu
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml

echo 'Adding Apache Doris Helm repository...'
helm repo add doris-repo https://charts.selectdb.com --force-update
helm repo update

echo 'Creating namespace for Doris...'
kubectl create namespace doris || true

echo 'Deploying Doris with ${var.fe_replicas} FE replica(s) and ${var.be_replicas} BE replica(s)...'
echo 'Installing Apache Doris...'
helm upgrade --install doris doris-repo/doris \
  --namespace doris \
  --values /root/doris-values.yaml \
  --set feSpec.replicas=${var.fe_replicas} \
  --set beSpec.replicas=${var.be_replicas} \
  --version ${var.doris_chart_version} \
  --wait --timeout 20m

echo 'Apache Doris installation complete!'
echo ''
echo '======================================'
echo 'Checking Doris pods status...'
kubectl get pods -n doris
echo ''
echo 'Checking Doris services...'
kubectl get svc -n doris
echo ''
echo '======================================'
      EOT
    ]
  }
}

resource "null_resource" "expose_doris_fe_nodeport" {
  count      = var.enable_load_balancer ? 1 : 0
  depends_on = [null_resource.install_doris]

  triggers = {
    mysql_node_port = local.fe_mysql_node_port
    http_node_port  = local.fe_http_node_port
  }

  connection {
    type        = "ssh"
    user        = "root"
    host        = hcloud_server.k8s_master.ipv4_address
    private_key = file(var.ssh_private_key_path)
  }

  provisioner "remote-exec" {
    inline = [
      <<-EOT
    set -eu
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml

if ! command -v python3 >/dev/null 2>&1; then
  echo "python3 not available on master node; skipping FE NodePort exposure" >&2
  exit 0
fi

if ! kubectl get namespace doris >/dev/null 2>&1; then
  echo "Namespace doris not found; skipping FE NodePort exposure"
  exit 0
fi

python3 - <<'PY'
import json
import subprocess
import sys

def load_fe_services():
    try:
        raw = subprocess.check_output([
            "kubectl", "get", "service",
            "-n", "doris",
            "-l", "app.kubernetes.io/component=fe",
            "-o", "json",
        ], text=True)
    except subprocess.CalledProcessError:
        return []
    data = json.loads(raw)
    return data.get("items", [])

services = load_fe_services()
if not services:
  print("No Doris FE services found; skipping FE NodePort exposure")
  sys.exit(0)

desired = {
  9030: ${local.fe_mysql_node_port},
  8030: ${local.fe_http_node_port},
}
desired_ports = set(desired)

def choose_service(candidate_services):
  fallback = None
  for svc in candidate_services:
    ports = svc.get("spec", {}).get("ports", [])
    port_numbers = {
      port.get("port")
      for port in ports
      if isinstance(port.get("port"), int)
    }
    if desired_ports.issubset(port_numbers):
      return svc
    if fallback is None and desired_ports & port_numbers:
      fallback = svc
  return fallback

cluster_ip_services = [
  svc for svc in services if svc.get("spec", {}).get("type") in (None, "ClusterIP")
]
service = choose_service(cluster_ip_services) or choose_service(services)

if service is None:
  print("No Doris FE service exposes required ports; skipping FE NodePort exposure")
  sys.exit(0)

selector = service.get("spec", {}).get("selector", {})
if not selector:
  print("Selected FE service missing selector; skipping FE NodePort exposure", file=sys.stderr)
  sys.exit(0)

ports = service.get("spec", {}).get("ports", [])
ports_by_number = {port.get("port"): port for port in ports}

ordered_ports = []
missing = []
for port_number, node_port in desired.items():
    port_info = ports_by_number.get(port_number)
    if not port_info:
        missing.append(port_number)
        continue
    target_port = port_info.get("targetPort", port_number)
    ordered_ports.append(
        {
            "name": port_info.get("name") or f"port-{port_number}",
            "protocol": port_info.get("protocol", "TCP"),
            "port": port_number,
            "targetPort": target_port,
            "nodePort": node_port,
        }
    )

if missing:
    print(f"Missing expected FE service ports: {missing}; skipping FE NodePort exposure", file=sys.stderr)
    sys.exit(0)

lines = []
lines.append("apiVersion: v1")
lines.append("kind: Service")
lines.append("metadata:")
lines.append("  name: doris-fe-public")
lines.append("  namespace: doris")
lines.append("  labels:")
lines.append("    app.kubernetes.io/managed-by: terraform")
lines.append("spec:")
lines.append("  type: NodePort")
lines.append("  selector:")
for key in sorted(selector):
    lines.append(f"    {key}: {selector[key]}")
lines.append("  ports:")
for port in ordered_ports:
    lines.append(f"    - name: {port['name']}")
    lines.append(f"      protocol: {port['protocol']}")
    lines.append(f"      port: {port['port']}")
    target = port["targetPort"]
    if isinstance(target, str):
        lines.append(f"      targetPort: \"{target}\"")
    else:
        lines.append(f"      targetPort: {target}")
    lines.append(f"      nodePort: {port['nodePort']}")

output = "\n".join(lines) + "\n"

with open("/root/doris-fe-loadbalancer.yaml", "w", encoding="utf-8") as fh:
    fh.write(output)

print("doris-fe-public service manifest generated")
PY

if [ -f /root/doris-fe-loadbalancer.yaml ]; then
  kubectl apply -f /root/doris-fe-loadbalancer.yaml
else
  echo "No NodePort manifest generated; skipping apply"
fi
EOT
    ]
  }

}

# Create kubeconfig for local access
resource "null_resource" "get_kubeconfig" {
  depends_on = [null_resource.install_doris]

  provisioner "local-exec" {
    command = <<-EOT
      scp -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -i ${var.ssh_private_key_path} root@${hcloud_server.k8s_master.ipv4_address}:/etc/rancher/k3s/k3s.yaml ${path.module}/kubeconfig
      sed -i 's|server: https://127.0.0.1:6443|server: https://${hcloud_server.k8s_master.ipv4_address}:6443|g' ${path.module}/kubeconfig
      echo "Kubeconfig saved to ${path.module}/kubeconfig"
      echo "Use: export KUBECONFIG=${path.module}/kubeconfig"
    EOT
  }
}
