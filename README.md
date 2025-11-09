# Apache Doris on Kubernetes - Hetzner Cloud

Complete Terraform infrastructure to deploy a production-ready Kubernetes cluster on Hetzner Cloud with Apache Doris pre-installed.

## Features

- ✅ Automated Kubernetes cluster setup (1 master + 3 workers)
- ✅ Passwordless SSH access using your existing SSH keys
- ✅ Apache Doris automatically installed via Helm
- ✅ Network isolation with private networking
- ✅ Firewall rules configured for K8s and Doris
- ✅ Kubeconfig automatically downloaded for local access
- ✅ All steps automated from infrastructure to running Doris

## Architecture

- **Master Node**: cpx31 (4 vCPU, 8 GB RAM)
- **Worker Nodes**: 3x cpx41 (8 vCPU, 16 GB RAM each)
- **Network**: Private network (10.0.0.0/16) + public IPs
- **Storage**: Local path provisioner for persistent volumes
- **Doris Components**:
  - 3 Frontend (FE) replicas for high availability
  - 3 Backend (BE) replicas for data storage and replication

## Prerequisites

1. **Hetzner Cloud Account** with API token
2. **Terraform** installed (v1.0+)
3. **SSH Key Pair** (already present: `id_rsa`, `id_rsa.pub`)

## Quick Start

### 1. Configure Variables

Copy the example configuration and add your Hetzner API token:

```bash
cp terraform.tfvars.example terraform.tfvars
```

Edit `terraform.tfvars` and replace `YOUR_HETZNER_API_TOKEN_HERE` with your actual token from `api-token.txt`.

### 2. Deploy the Cluster

Run the deployment script:

```bash
chmod +x deploy.sh
./deploy.sh
```

This will:
- Initialize Terraform
- Create the infrastructure (servers, network, firewall)
- Install Kubernetes on all nodes
- Join worker nodes to the cluster
- Install Helm
- Deploy Apache Doris
- Download kubeconfig for local access
- **Automatically setup port forwarding for Doris (9030, 8030)**

**Deployment time**: ~15-20 minutes

**Port Forwarding**: The deployment automatically starts port forwarding so you can immediately connect to Doris at `localhost:9030` (MySQL) and `localhost:8030` (Web UI).

### 3. Access Your Cluster

```bash
# Set kubeconfig (done automatically by deploy.sh)
export KUBECONFIG=./kubeconfig

# Check cluster nodes
kubectl get nodes

# Check Doris pods
kubectl get pods -n doris

# Check Doris services
kubectl get svc -n doris
```

### 4. Connect to Apache Doris

**Port forwarding is automatically active after deployment!**

**Option A: MySQL Client / DBeaver**

Doris is immediately accessible at:
- **Host**: `localhost`
- **Port**: `9030`
- **Username**: `root`
- **Password**: `doris123`

```bash
# Connect with MySQL client
mysql -h 127.0.0.1 -P 9030 -u root -pdoris123
```

For DBeaver setup, see **[DBEAVER-CONNECTION.md](DBEAVER-CONNECTION.md)** for detailed instructions.

**Option B: Access Web UI**

Open your browser to:
```
http://localhost:8030
```

Login: `root` / `doris123`

**Option C: Manage Port Forwarding**

```bash
# Check status
./port-forward.sh status

# Restart if needed
./port-forward.sh restart

# Stop port forwarding
./port-forward.sh stop
```

**Option C: SSH to Master and Access Directly**

```bash
# SSH to master (passwordless)
ssh -i ./id_rsa root@<MASTER_IP>

# Access Doris from within cluster
kubectl get svc -n doris
mysql -h <doris-fe-service-ip> -P 9030 -u root -p
```

## File Structure

```
.
├── main.tf                      # Main Terraform configuration
├── variables.tf                 # Variable definitions
├── outputs.tf                   # Output definitions
├── terraform.tfvars            # Your configuration (create from .example)
├── terraform.tfvars.example    # Example configuration template
├── cloud-init-master.yaml      # K8s master initialization script
├── cloud-init-worker.yaml      # K8s worker initialization script
├── doris-values.yaml           # Helm values for Apache Doris
├── deploy.sh                   # Deployment automation script
├── destroy.sh                  # Cleanup script
├── id_rsa                      # SSH private key
├── id_rsa.pub                  # SSH public key
└── README.md                   # This file
```

## Configuration Options

### Server Types

Modify in `terraform.tfvars`:

```hcl
master_server_type = "cpx31"  # 4 vCPU, 8 GB RAM
worker_server_type = "cpx41"  # 8 vCPU, 16 GB RAM
worker_count = 3              # Number of workers
```

Available server types:
- `cx21`: 2 vCPU, 4 GB RAM
- `cpx31`: 4 vCPU, 8 GB RAM
- `cpx41`: 8 vCPU, 16 GB RAM (recommended for Doris)
- `cpx51`: 16 vCPU, 32 GB RAM

### Location

```hcl
location = "nbg1"  # Nuremberg, Germany
```

Available locations:
- `fsn1`: Falkenstein, Germany
- `nbg1`: Nuremberg, Germany
- `hel1`: Helsinki, Finland
- `ash`: Ashburn, USA
- `hil`: Hillsboro, USA

### Doris Configuration

Edit `doris-values.yaml` to customize:
- Number of FE/BE replicas
- Resource allocations (CPU, memory)
- Storage sizes
- Passwords and authentication

## Common Operations

### Scale Workers

```bash
# Edit terraform.tfvars
worker_count = 5

# Apply changes
terraform apply -var-file=terraform.tfvars -auto-approve
```

### SSH Access (Passwordless)

```bash
# Master node
ssh -i ./id_rsa root@<MASTER_IP>

# Worker nodes
ssh -i ./id_rsa root@<WORKER_IP>
```

### View Doris Logs

```bash
# FE logs
kubectl logs -n doris -l app=doris-fe

# BE logs
kubectl logs -n doris -l app=doris-be
```

### Restart Doris Components

```bash
# Restart FE
kubectl rollout restart statefulset -n doris doris-fe

# Restart BE
kubectl rollout restart statefulset -n doris doris-be
```

## Cleanup

To destroy all resources:

```bash
chmod +x destroy.sh
./destroy.sh
```

Or manually:

```bash
terraform destroy -var-file=terraform.tfvars -auto-approve
```

## Costs

Estimated monthly costs (Hetzner Cloud pricing):
- Master node (cpx31): ~€20/month
- 3x Worker nodes (cpx41): ~€95/month
- **Total**: ~€115/month

## Troubleshooting

### Cloud-init not completing

```bash
# SSH to node and check
ssh -i ./id_rsa root@<NODE_IP>
cloud-init status
journalctl -u cloud-init
```

### Doris pods not starting

```bash
# Check pod status
kubectl describe pod -n doris <POD_NAME>

# Check events
kubectl get events -n doris --sort-by='.lastTimestamp'

# Check logs
kubectl logs -n doris <POD_NAME>
```

### Cannot connect to cluster

```bash
# Verify kubeconfig
export KUBECONFIG=./kubeconfig
kubectl cluster-info

# Check master node is accessible
ping <MASTER_IP>
ssh -i ./id_rsa root@<MASTER_IP>
```

## Security Notes

1. **Change default passwords**: Edit `doris-values.yaml` and change `rootPassword`
2. **Restrict firewall**: Modify firewall rules in `main.tf` to limit source IPs
3. **Secure SSH keys**: Keep your `id_rsa` private key secure
4. **API token**: Keep your Hetzner API token in `api-token.txt` secure

## Apache Doris Documentation

- [Official Documentation](https://doris.apache.org/docs/dev/summary/basic-summary)
- [SQL Reference](https://doris.apache.org/docs/dev/sql-manual/sql-reference/Data-Definition-Statements/Create/CREATE-TABLE)
- [Data Import](https://doris.apache.org/docs/dev/data-operate/import/import-way/stream-load-manual)

## Support

For issues:
- Terraform/Infrastructure: Check Terraform logs
- Kubernetes: `kubectl describe` and `kubectl logs`
- Doris: Check Doris documentation and pod logs

## License

This configuration is provided as-is for educational and production use.
