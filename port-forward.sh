#!/bin/bash
# Port Forwarding Management Script for Apache Doris

set -e

export KUBECONFIG=./kubeconfig

ACTION="${1:-start}"

PID_MYSQL=".port-forward-mysql.pid"
PID_WEBUI=".port-forward-webui.pid"

start_forwarding() {
    echo "Starting port forwarding for Apache Doris..."
    
    # Check if kubectl can connect
    if ! kubectl cluster-info &>/dev/null; then
        echo "Error: Cannot connect to Kubernetes cluster"
        echo "Make sure kubeconfig is properly configured"
        exit 1
    fi
    
    # Check if Doris service exists
    if ! kubectl get svc -n doris doris-fe &>/dev/null; then
        echo "Error: Doris FE service not found"
        echo "Make sure Apache Doris is deployed"
        exit 1
    fi
    
    # Kill existing port forwards if any
    if [ -f "$PID_MYSQL" ]; then
        OLD_PID=$(cat "$PID_MYSQL")
        if ps -p "$OLD_PID" > /dev/null 2>&1; then
            echo "Stopping existing MySQL port forward (PID: $OLD_PID)..."
            kill "$OLD_PID" 2>/dev/null || true
        fi
        rm -f "$PID_MYSQL"
    fi
    
    if [ -f "$PID_WEBUI" ]; then
        OLD_PID=$(cat "$PID_WEBUI")
        if ps -p "$OLD_PID" > /dev/null 2>&1; then
            echo "Stopping existing Web UI port forward (PID: $OLD_PID)..."
            kill "$OLD_PID" 2>/dev/null || true
        fi
        rm -f "$PID_WEBUI"
    fi
    
    # Also kill by port number in case PID files are missing
    pkill -f "port-forward.*doris-fe.*9030" 2>/dev/null || true
    pkill -f "port-forward.*doris-fe.*8030" 2>/dev/null || true
    sleep 2
    
    # Start new port forwards
    echo "Starting MySQL port forwarding (9030)..."
    kubectl port-forward -n doris svc/doris-fe 9030:9030 >/dev/null 2>&1 &
    MYSQL_PF_PID=$!
    echo "$MYSQL_PF_PID" > "$PID_MYSQL"
    
    echo "Starting Web UI port forwarding (8030)..."
    kubectl port-forward -n doris svc/doris-fe 8030:8030 >/dev/null 2>&1 &
    WEBUI_PF_PID=$!
    echo "$WEBUI_PF_PID" > "$PID_WEBUI"
    
    # Wait for port forwards to establish
    sleep 3
    
    # Verify port forwards are working
    echo ""
    if ps -p "$MYSQL_PF_PID" > /dev/null && netstat -tuln 2>/dev/null | grep -q ":9030 "; then
        echo "✓ MySQL port forwarding active on localhost:9030 (PID: $MYSQL_PF_PID)"
    else
        echo "⚠ Warning: MySQL port forward may not be active"
    fi
    
    if ps -p "$WEBUI_PF_PID" > /dev/null && netstat -tuln 2>/dev/null | grep -q ":8030 "; then
        echo "✓ Web UI port forwarding active on http://localhost:8030 (PID: $WEBUI_PF_PID)"
    else
        echo "⚠ Warning: Web UI port forward may not be active"
    fi
    
    echo ""
    echo "Port forwarding is now active!"
    echo ""
    echo "Connection Details:"
    echo "  MySQL:  localhost:9030 (user: root, password: doris123)"
    echo "  Web UI: http://localhost:8030"
    echo ""
    echo "To stop: $0 stop"
}

stop_forwarding() {
    echo "Stopping port forwarding..."
    
    STOPPED=0
    
    if [ -f "$PID_MYSQL" ]; then
        PID=$(cat "$PID_MYSQL")
        if ps -p "$PID" > /dev/null 2>&1; then
            echo "Stopping MySQL port forward (PID: $PID)..."
            kill "$PID" 2>/dev/null || true
            STOPPED=$((STOPPED + 1))
        fi
        rm -f "$PID_MYSQL"
    fi
    
    if [ -f "$PID_WEBUI" ]; then
        PID=$(cat "$PID_WEBUI")
        if ps -p "$PID" > /dev/null 2>&1; then
            echo "Stopping Web UI port forward (PID: $PID)..."
            kill "$PID" 2>/dev/null || true
            STOPPED=$((STOPPED + 1))
        fi
        rm -f "$PID_WEBUI"
    fi
    
    # Also kill by process name in case PID files are stale
    if pkill -f "port-forward.*doris-fe" 2>/dev/null; then
        STOPPED=$((STOPPED + 1))
    fi
    
    if [ $STOPPED -gt 0 ]; then
        echo "Port forwarding stopped."
    else
        echo "No active port forwarding found."
    fi
}

status_forwarding() {
    echo "Port Forwarding Status:"
    echo ""
    
    ACTIVE=0
    
    if [ -f "$PID_MYSQL" ]; then
        PID=$(cat "$PID_MYSQL")
        if ps -p "$PID" > /dev/null 2>&1; then
            echo "✓ MySQL (9030): Active (PID: $PID)"
            ACTIVE=$((ACTIVE + 1))
        else
            echo "✗ MySQL (9030): PID file exists but process not running"
        fi
    else
        echo "✗ MySQL (9030): Not running"
    fi
    
    if [ -f "$PID_WEBUI" ]; then
        PID=$(cat "$PID_WEBUI")
        if ps -p "$PID" > /dev/null 2>&1; then
            echo "✓ Web UI (8030): Active (PID: $PID)"
            ACTIVE=$((ACTIVE + 1))
        else
            echo "✗ Web UI (8030): PID file exists but process not running"
        fi
    else
        echo "✗ Web UI (8030): Not running"
    fi
    
    echo ""
    if [ $ACTIVE -eq 2 ]; then
        echo "Status: All port forwards are active"
        echo ""
        echo "Connect to Doris:"
        echo "  mysql -h 127.0.0.1 -P 9030 -u root -pdoris123"
        echo "  http://localhost:8030"
    elif [ $ACTIVE -gt 0 ]; then
        echo "Status: Partial - some port forwards are not running"
        echo "Run: $0 restart"
    else
        echo "Status: Port forwarding is not active"
        echo "Run: $0 start"
    fi
}

case "$ACTION" in
    start)
        start_forwarding
        ;;
    stop)
        stop_forwarding
        ;;
    restart)
        stop_forwarding
        sleep 2
        start_forwarding
        ;;
    status)
        status_forwarding
        ;;
    *)
        echo "Usage: $0 {start|stop|restart|status}"
        echo ""
        echo "Commands:"
        echo "  start   - Start port forwarding for Doris (9030, 8030)"
        echo "  stop    - Stop all port forwarding"
        echo "  restart - Restart port forwarding"
        echo "  status  - Check port forwarding status"
        echo ""
        echo "Example:"
        echo "  $0 start"
        exit 1
        ;;
esac
