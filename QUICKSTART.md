# Quick Start Guide - Apache Doris on Hetzner Cloud

## 🚀 Deploy in 3 Steps

### Step 1: Verify Setup
```bash
./preflight-check.sh
```

### Step 2: Deploy Cluster
```bash
./deploy.sh
```
⏱️ Takes ~15-20 minutes

### Step 3: Access Doris
```bash
# Set kubeconfig
export KUBECONFIG=./kubeconfig

# Check pods
kubectl get pods -n doris

# Port-forward to Doris
kubectl port-forward -n doris svc/doris-fe 9030:9030 &

# Connect
mysql -h 127.0.0.1 -P 9030 -u root -p
# Password: doris123
```

## 📋 What You Get

- ✅ **1 Master Node**: 4 vCPU, 8 GB RAM
- ✅ **3 Worker Nodes**: 8 vCPU, 16 GB RAM each
- ✅ **Kubernetes 1.28**: Fully configured cluster
- ✅ **Apache Doris**: 3 FE + 3 BE replicas
- ✅ **SSH Access**: Passwordless with your keys
- ✅ **Private Network**: Secure internal communication
- ✅ **Firewall**: Pre-configured rules

## 🔧 Helper Scripts

### Doris Operations
```bash
./doris-helper.sh
```
Interactive menu for:
- Check cluster status
- View logs
- Port-forward services
- Scale components
- Restart services

### Pre-flight Check
```bash
./preflight-check.sh
```
Validates all requirements before deployment

### Cleanup
```bash
./destroy.sh
```
Removes all resources from Hetzner Cloud

## 🔑 Passwordless SSH

Already configured! Use:
```bash
# Master node
ssh -i ./id_rsa root@<MASTER_IP>

# Get master IP
terraform output master_ip
```

## 💾 Accessing Doris

### Method 1: Port Forward (Recommended)
```bash
# MySQL Protocol (Port 9030)
kubectl port-forward -n doris svc/doris-fe 9030:9030
mysql -h 127.0.0.1 -P 9030 -u root -p

# Web UI (Port 8030)
kubectl port-forward -n doris svc/doris-fe 8030:8030
# Open: http://localhost:8030
```

### Method 2: From Master Node
```bash
ssh -i ./id_rsa root@<MASTER_IP>
kubectl get svc -n doris
mysql -h <doris-fe-internal-ip> -P 9030 -u root -p
```

### Method 3: Helper Script
```bash
./doris-helper.sh
# Select option 6: Port-forward to Doris FE (MySQL)
```

## 📝 Try Sample Queries

See `doris-examples.sql` for complete examples:

```sql
-- Create database
CREATE DATABASE demo;
USE demo;

-- Create table
CREATE TABLE users (
    user_id BIGINT NOT NULL,
    username VARCHAR(50) NOT NULL,
    email VARCHAR(100),
    balance DECIMAL(10, 2)
)
DUPLICATE KEY(user_id)
DISTRIBUTED BY HASH(user_id) BUCKETS 10
PROPERTIES ("replication_num" = "3");

-- Insert data
INSERT INTO users VALUES 
(1, 'alice', 'alice@example.com', 1500.50),
(2, 'bob', 'bob@example.com', 2300.00);

-- Query
SELECT * FROM users;
```

## 🔍 Monitoring

### Check Cluster Health
```bash
export KUBECONFIG=./kubeconfig
kubectl get nodes
kubectl get pods -n doris
```

### View Logs
```bash
# FE logs
kubectl logs -n doris -l app=doris-fe

# BE logs
kubectl logs -n doris -l app=doris-be
```

### Check Doris Status
```sql
-- In MySQL client
SHOW FRONTENDS\G
SHOW BACKENDS\G
```

## 🛠️ Common Tasks

### Scale Workers
Edit `terraform.tfvars`:
```hcl
worker_count = 5
```
Then:
```bash
terraform apply -var-file=terraform.tfvars -auto-approve
```

### Scale Doris BE
```bash
kubectl scale statefulset doris-be -n doris --replicas=5
```

### Restart Doris
```bash
# Restart FE
kubectl rollout restart statefulset doris-fe -n doris

# Restart BE
kubectl rollout restart statefulset doris-be -n doris
```

## 💰 Cost Estimate

~€115/month for:
- 1x cpx31 (Master): €20/month
- 3x cpx41 (Workers): €95/month
- Network: Free
- Storage: Included

## 🆘 Troubleshooting

### Pods not starting?
```bash
kubectl describe pod -n doris <POD_NAME>
kubectl logs -n doris <POD_NAME>
```

### Can't connect to cluster?
```bash
# Check kubeconfig
cat kubeconfig
kubectl cluster-info

# Verify master is accessible
ping <MASTER_IP>
```

### Terraform errors?
```bash
# Check state
terraform show

# Validate configuration
terraform validate

# Re-initialize
terraform init -upgrade
```

## 📚 Resources

- [Full README](README.md) - Complete documentation
- [Doris Examples](doris-examples.sql) - SQL query examples
- [Doris Docs](https://doris.apache.org/docs/dev/) - Official documentation
- [Terraform Docs](https://registry.terraform.io/providers/hetznercloud/hcloud/latest/docs) - Hetzner provider

## 🔐 Security Notes

1. **Change default password**: Edit `doris-values.yaml` before deployment
2. **Secure SSH keys**: Keep `id_rsa` private and secure
3. **Restrict firewall**: Modify `main.tf` to limit source IPs
4. **Protect API token**: Keep `api-token.txt` secure

## 📞 Getting Help

1. Check pod status: `kubectl get pods -n doris -o wide`
2. View logs: `kubectl logs -n doris <POD_NAME>`
3. Check events: `kubectl get events -n doris --sort-by='.lastTimestamp'`
4. Use helper script: `./doris-helper.sh`

---

**Ready to deploy?** Run: `./deploy.sh`

**Need to destroy?** Run: `./destroy.sh`
