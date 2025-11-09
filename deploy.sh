#!/bin/bash
set -e
set -o pipefail

FE_REPLICAS_ARG=""
BE_REPLICAS_ARG=""

usage() {
    cat <<EOF
Usage: $0 [--fe-replicas <count>] [--be-replicas <count>]

Optional flags let you override Doris replica counts in a single run.
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --fe-replicas)
            if [[ -z "${2:-}" ]]; then
                echo "Error: --fe-replicas expects a numeric value" >&2
                usage
                exit 1
            fi
            FE_REPLICAS_ARG="$2"
            shift 2
            ;;
        --be-replicas)
            if [[ -z "${2:-}" ]]; then
                echo "Error: --be-replicas expects a numeric value" >&2
                usage
                exit 1
            fi
            BE_REPLICAS_ARG="$2"
            shift 2
            ;;
        --help|-h)
            usage
            exit 0
            ;;
        *)
            echo "Unknown option: $1" >&2
            usage
            exit 1
            ;;
    esac
done

TF_VARS=()
if [[ -n "$FE_REPLICAS_ARG" ]]; then
    if ! [[ "$FE_REPLICAS_ARG" =~ ^[0-9]+$ ]]; then
        echo "Error: --fe-replicas must be an integer" >&2
        exit 1
    fi
    TF_VARS+=("-var" "fe_replicas=${FE_REPLICAS_ARG}")
fi

if [[ -n "$BE_REPLICAS_ARG" ]]; then
    if ! [[ "$BE_REPLICAS_ARG" =~ ^[0-9]+$ ]]; then
        echo "Error: --be-replicas must be an integer" >&2
        exit 1
    fi
    TF_VARS+=("-var" "be_replicas=${BE_REPLICAS_ARG}")
fi

if [[ -n "$FE_REPLICAS_ARG" || -n "$BE_REPLICAS_ARG" ]]; then
    FE_DISPLAY=${FE_REPLICAS_ARG:-"(default)"}
    BE_DISPLAY=${BE_REPLICAS_ARG:-"(default)"}
    echo "Replica overrides: FE=${FE_DISPLAY} BE=${BE_DISPLAY}"
fi

echo "=================================================="
echo "Apache Doris on Kubernetes - Deployment Script"
echo "=================================================="
echo ""

# Check if required files exist
if [ ! -f "id_rsa" ] || [ ! -f "id_rsa.pub" ]; then
    echo "Error: SSH keys not found!"
    echo "Please ensure id_rsa and id_rsa.pub exist in the current directory."
    exit 1
fi

if [ ! -f "terraform.tfvars" ]; then
    echo "Error: terraform.tfvars not found!"
    echo "Please create terraform.tfvars from terraform.tfvars.example"
    echo "and add your Hetzner API token."
    exit 1
fi

# Check if Terraform is installed
if ! command -v terraform &> /dev/null; then
    echo "Error: Terraform is not installed!"
    echo "Please install Terraform: https://www.terraform.io/downloads"
    exit 1
fi

echo "Step 1: Initializing Terraform..."
terraform init

echo ""
echo "Step 2: Validating Terraform configuration..."
terraform validate

echo ""
echo "Step 3: Planning Terraform deployment..."
terraform plan -var-file=terraform.tfvars "${TF_VARS[@]}"

echo ""
read -p "Do you want to proceed with the deployment? (yes/no): " CONFIRM
if [ "$CONFIRM" != "yes" ]; then
    echo "Deployment cancelled."
    exit 0
fi

echo ""
echo "Step 4: Applying Terraform configuration..."
echo "This will take approximately 15-20 minutes..."
terraform apply -var-file=terraform.tfvars "${TF_VARS[@]}" -auto-approve

EXPECTED_FE=$(terraform output -raw doris_fe_replicas 2>/dev/null || echo "0")
EXPECTED_BE=$(terraform output -raw doris_be_replicas 2>/dev/null || echo "0")
if [[ "$EXPECTED_FE" -lt 1 ]]; then
    EXPECTED_FE=1
fi
if [[ "$EXPECTED_BE" -lt 1 ]]; then
    EXPECTED_BE=1
fi

LB_IP=$(terraform output -raw doris_load_balancer_ip 2>/dev/null || echo "")
if [[ -z "$LB_IP" ]]; then
    LB_IP="N/A"
fi

echo ""
echo "=================================================="
echo "Deployment Complete!"
echo "=================================================="
echo ""

# Get master IP
MASTER_IP=$(terraform output -raw master_ip 2>/dev/null || echo "N/A")

echo "Cluster Information:"
echo "-------------------"
terraform output cluster_info

echo ""
echo "Configuring kubectl..."
export KUBECONFIG=./kubeconfig

echo ""
echo "Waiting for Doris pods to be ready..."
echo "This may take a few minutes..."

# Wait for doris namespace
echo -n "Checking for Doris namespace..."
for i in {1..30}; do
    if kubectl get namespace doris &>/dev/null; then
        echo " found!"
        break
    fi
    echo -n "."
    sleep 2
done

# Wait for Doris FE service
FE_SERVICE=""
echo -n "Waiting for Doris FE service..."
for i in {1..60}; do
    FE_SERVICE=$(kubectl get svc -n doris --no-headers 2>/dev/null | awk '/-fe/ {print $1; exit}')
    if [[ -n "$FE_SERVICE" ]]; then
        echo " ${FE_SERVICE} ready!"
        break
    fi
    echo -n "."
    sleep 3
done

if [[ -z "$FE_SERVICE" ]]; then
    echo ""
    echo "Error: Timed out waiting for a Doris FE service."
    exit 1
fi

READY_FE=0
TOTAL_FE=0
echo -n "Waiting for Doris FE pods (${EXPECTED_FE} expected)..."
for i in {1..120}; do
    READY_FE=$(kubectl get pods -n doris --no-headers 2>/dev/null | awk '/-fe-/{ if ($3 == "Running") ready++ } END { print ready+0 }')
    TOTAL_FE=$(kubectl get pods -n doris --no-headers 2>/dev/null | awk '/-fe-/{ count++ } END { print count+0 }')
    if [[ "$READY_FE" -ge "$EXPECTED_FE" && "$TOTAL_FE" -ge "$EXPECTED_FE" ]]; then
        echo " $READY_FE pod(s) running!"
        break
    fi
    echo -n "."
    sleep 5
done

if [[ "$READY_FE" -lt "$EXPECTED_FE" ]]; then
    echo ""
    echo "Warning: Only $READY_FE FE pod(s) running (expected $EXPECTED_FE)."
fi

READY_BE=0
TOTAL_BE=0
echo -n "Waiting for Doris BE pods (${EXPECTED_BE} expected)..."
for i in {1..180}; do
    READY_BE=$(kubectl get pods -n doris --no-headers 2>/dev/null | awk '/-be-/{ if ($3 == "Running") ready++ } END { print ready+0 }')
    TOTAL_BE=$(kubectl get pods -n doris --no-headers 2>/dev/null | awk '/-be-/{ count++ } END { print count+0 }')
    if [[ "$READY_BE" -ge "$EXPECTED_BE" && "$TOTAL_BE" -ge "$EXPECTED_BE" ]]; then
        echo " $READY_BE pod(s) running!"
        break
    fi
    echo -n "."
    sleep 5
done

if [[ "$READY_BE" -lt "$EXPECTED_BE" ]]; then
    echo ""
    echo "Warning: Only $READY_BE BE pod(s) running (expected $EXPECTED_BE)."
fi

if [[ "$LB_IP" != "N/A" ]]; then
    echo -n "Waiting for public service doris-fe-public..."
    SERVICE_READY=false
    for i in {1..60}; do
        if kubectl get svc -n doris doris-fe-public &>/dev/null; then
            SERVICE_READY=true
            echo " ready!"
            break
        fi
        echo -n "."
        sleep 2
    done
    if [[ "$SERVICE_READY" != true ]]; then
        echo ""
        echo "Warning: doris-fe-public service not detected; load balancer traffic may fail."
    fi
fi

echo ""
echo "Setting up port forwarding for Doris..."
echo ""

# Kill any existing port forwards on 9030 and 8030
pkill -f "port-forward.*${FE_SERVICE}.*9030" 2>/dev/null || true
pkill -f "port-forward.*${FE_SERVICE}.*8030" 2>/dev/null || true
sleep 2

# Start port forwarding in background
echo "Starting MySQL port forwarding (9030)..."
kubectl port-forward -n doris svc/${FE_SERVICE} 9030:9030 >/dev/null 2>&1 &
MYSQL_PF_PID=$!

echo "Starting Web UI port forwarding (8030)..."
kubectl port-forward -n doris svc/${FE_SERVICE} 8030:8030 >/dev/null 2>&1 &
WEBUI_PF_PID=$!

# Wait a moment for port forwards to establish
sleep 3

# Test if port forwards are working
if netstat -tuln | grep -q ":9030 "; then
    echo "✓ MySQL port (9030) is now accessible at localhost:9030"
else
    echo "⚠ Warning: MySQL port forward may not be active"
fi

if netstat -tuln | grep -q ":8030 "; then
    echo "✓ Web UI port (8030) is now accessible at http://localhost:8030"
else
    echo "⚠ Warning: Web UI port forward may not be active"
fi

# Save PID info
echo "$MYSQL_PF_PID" > .port-forward-mysql.pid
echo "$WEBUI_PF_PID" > .port-forward-webui.pid

echo ""
echo "=================================================="
echo "Deployment Complete!"
echo "=================================================="
echo ""

echo "Cluster Information:"
echo "-------------------"
terraform output cluster_info

echo ""
echo "Port Forwarding Active:"
echo "----------------------"
echo "MySQL Protocol:  localhost:9030"
echo "Web UI:         http://localhost:8030"
echo "FE Service:     ${FE_SERVICE}"
echo ""
echo "Public Load Balancer:"
echo "---------------------"
if [[ "$LB_IP" != "N/A" ]]; then
    echo "MySQL Protocol:  ${LB_IP}:9030"
    echo "Web UI:         http://${LB_IP}:8030"
else
    echo "(load balancer disabled)"
fi
echo ""
echo "PID Files: .port-forward-mysql.pid, .port-forward-webui.pid"
echo ""

echo "Connection Details:"
echo "------------------"
echo "DBeaver/MySQL Client Connection:"
echo "  Host:     localhost"
echo "  Port:     9030"
echo "  Username: root"
echo "  Password: doris123"
echo "  Driver:   MySQL 8+"
echo ""
echo "JDBC URL: jdbc:mysql://localhost:9030/"
echo ""

echo "Quick Commands:"
echo "--------------"
echo "1. Connect with MySQL client:"
echo "   mysql -h 127.0.0.1 -P 9030 -u root -pdoris123"
echo ""
echo "2. Access Web UI:"
echo "   http://localhost:8030"
echo ""
echo "3. Check cluster status:"
echo "   kubectl get nodes"
echo "   kubectl get pods -n doris"
echo ""
echo "4. SSH to master node:"
echo "   ssh -i ./id_rsa cluster@${MASTER_IP}"
echo ""
echo "5. Stop port forwarding:"
echo "   kill \$(cat .port-forward-mysql.pid .port-forward-webui.pid)"
echo ""
echo "6. Restart port forwarding:"
echo "   kubectl port-forward -n doris svc/${FE_SERVICE} 9030:9030 &"
echo "   kubectl port-forward -n doris svc/${FE_SERVICE} 8030:8030 &"
echo ""
echo "Public Endpoints (Hetzner Load Balancer):"
if [[ "$LB_IP" != "N/A" ]]; then
    echo "   MySQL: mysql -h ${LB_IP} -P 9030 -u root -pdoris123"
    echo "   Web UI: http://${LB_IP}:8030"
else
    echo "   Load balancer disabled; use port-forwarding above."
fi
echo ""
echo "Replica Targets & Scaling:"
echo "-------------------------"
echo "Frontend pods running: ${READY_FE}/${EXPECTED_FE}"
echo "Backend pods running:  ${READY_BE}/${EXPECTED_BE}"
echo "deploy.sh override:   ./deploy.sh --fe-replicas <count> --be-replicas <count>"
echo "Terraform scale-up: terraform apply -var-file=terraform.tfvars -var \"fe_replicas=<count>\" -var \"be_replicas=<count>\""
echo "Helm scale-up:      KUBECONFIG=./kubeconfig helm upgrade --install doris doris-repo/doris -n doris --set feSpec.replicas=<count> --set beSpec.replicas=<count>"
echo ""
echo "=================================================="
echo ""
echo "📊 Apache Doris is now accessible via DBeaver!"
echo "   Use the connection details above to connect."
echo ""
echo "=================================================="
