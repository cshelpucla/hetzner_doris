#!/bin/bash
set -e

echo "=================================================="
echo "Destroying Apache Doris Kubernetes Cluster"
echo "=================================================="
echo ""

read -p "Are you sure you want to destroy the cluster? (yes/no): " CONFIRM
if [ "$CONFIRM" != "yes" ]; then
    echo "Destruction cancelled."
    exit 0
fi

echo ""
echo "Destroying Terraform resources..."
terraform destroy -var-file=terraform.tfvars -auto-approve

echo ""
echo "Stopping port forwarding..."
if [ -f ".port-forward-mysql.pid" ] || [ -f ".port-forward-webui.pid" ]; then
    ./port-forward.sh stop 2>/dev/null || {
        # Fallback if script fails
        pkill -f "port-forward.*doris-fe" 2>/dev/null || true
        rm -f .port-forward-mysql.pid .port-forward-webui.pid
    }
fi

echo ""
echo "Cleaning up local files..."
rm -f kubeconfig join-command.sh
rm -f .port-forward-mysql.pid .port-forward-webui.pid

echo ""
echo "=================================================="
echo "Cluster destroyed successfully!"
echo "=================================================="
