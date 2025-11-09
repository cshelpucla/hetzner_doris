#!/bin/bash
# Helper script for common Apache Doris operations

set -e

export KUBECONFIG=./kubeconfig

show_menu() {
    echo ""
    echo "=============================================="
    echo "Apache Doris on Kubernetes - Helper Menu"
    echo "=============================================="
    echo "1.  Check cluster status"
    echo "2.  Check Doris pods"
    echo "3.  Check Doris services"
    echo "4.  View Doris FE logs"
    echo "5.  View Doris BE logs"
    echo "6.  Port-forward to Doris FE (MySQL - port 9030)"
    echo "7.  Port-forward to Doris Web UI (port 8030)"
    echo "8.  Get Doris connection info"
    echo "9.  SSH to master node"
    echo "10. Scale Doris BE replicas"
    echo "11. Restart Doris FE"
    echo "12. Restart Doris BE"
    echo "13. Show all Doris resources"
    echo "14. Get kubeconfig"
    echo "0.  Exit"
    echo "=============================================="
}

check_kubeconfig() {
    if [ ! -f "./kubeconfig" ]; then
        echo "Error: kubeconfig not found. Has the cluster been deployed?"
        exit 1
    fi
}

case "${1:-menu}" in
    1|status)
        check_kubeconfig
        echo "Cluster Nodes:"
        kubectl get nodes -o wide
        ;;
    2|pods)
        check_kubeconfig
        echo "Doris Pods:"
        kubectl get pods -n doris -o wide
        ;;
    3|services)
        check_kubeconfig
        echo "Doris Services:"
        kubectl get svc -n doris
        ;;
    4|fe-logs)
        check_kubeconfig
        POD=$(kubectl get pods -n doris -l app=doris-fe -o jsonpath='{.items[0].metadata.name}')
        echo "Showing logs for $POD..."
        kubectl logs -n doris $POD --tail=100 -f
        ;;
    5|be-logs)
        check_kubeconfig
        POD=$(kubectl get pods -n doris -l app=doris-be -o jsonpath='{.items[0].metadata.name}')
        echo "Showing logs for $POD..."
        kubectl logs -n doris $POD --tail=100 -f
        ;;
    6|port-forward-mysql)
        check_kubeconfig
        echo "Port-forwarding to Doris FE MySQL port (9030)..."
        echo "Connect with: mysql -h 127.0.0.1 -P 9030 -u root -p"
        echo "Password: doris123"
        kubectl port-forward -n doris svc/doris-fe 9030:9030
        ;;
    7|port-forward-web)
        check_kubeconfig
        echo "Port-forwarding to Doris Web UI (8030)..."
        echo "Access at: http://localhost:8030"
        kubectl port-forward -n doris svc/doris-fe 8030:8030
        ;;
    8|connection-info)
        check_kubeconfig
        echo "Doris Connection Information:"
        echo "=============================="
        echo ""
        echo "Frontend (FE) Services:"
        kubectl get svc -n doris | grep fe
        echo ""
        echo "Backend (BE) Services:"
        kubectl get svc -n doris | grep be
        echo ""
        echo "To connect from outside cluster:"
        echo "1. Port-forward: kubectl port-forward -n doris svc/doris-fe 9030:9030"
        echo "2. Connect: mysql -h 127.0.0.1 -P 9030 -u root -p"
        echo "   Password: doris123"
        ;;
    9|ssh)
        MASTER_IP=$(terraform output -raw master_ip 2>/dev/null)
        if [ -z "$MASTER_IP" ]; then
            echo "Error: Cannot get master IP from Terraform"
            exit 1
        fi
        echo "Connecting to master node at $MASTER_IP..."
        ssh -i ./id_rsa root@$MASTER_IP
        ;;
    10|scale-be)
        check_kubeconfig
        read -p "Enter number of BE replicas: " REPLICAS
        echo "Scaling Doris BE to $REPLICAS replicas..."
        kubectl scale statefulset doris-be -n doris --replicas=$REPLICAS
        echo "Waiting for pods to be ready..."
        kubectl wait --for=condition=ready pod -l app=doris-be -n doris --timeout=300s
        kubectl get pods -n doris -l app=doris-be
        ;;
    11|restart-fe)
        check_kubeconfig
        echo "Restarting Doris FE..."
        kubectl rollout restart statefulset doris-fe -n doris
        kubectl rollout status statefulset doris-fe -n doris
        ;;
    12|restart-be)
        check_kubeconfig
        echo "Restarting Doris BE..."
        kubectl rollout restart statefulset doris-be -n doris
        kubectl rollout status statefulset doris-be -n doris
        ;;
    13|all-resources)
        check_kubeconfig
        echo "All Doris Resources:"
        echo "==================="
        kubectl get all -n doris
        ;;
    14|kubeconfig)
        if [ -f "./kubeconfig" ]; then
            echo "Kubeconfig location: $(pwd)/kubeconfig"
            echo ""
            echo "To use it, run:"
            echo "export KUBECONFIG=$(pwd)/kubeconfig"
        else
            echo "Error: kubeconfig not found"
        fi
        ;;
    menu)
        while true; do
            show_menu
            read -p "Select option: " choice
            case $choice in
                0) echo "Goodbye!"; exit 0;;
                1) $0 status; read -p "Press Enter to continue...";;
                2) $0 pods; read -p "Press Enter to continue...";;
                3) $0 services; read -p "Press Enter to continue...";;
                4) $0 fe-logs;;
                5) $0 be-logs;;
                6) $0 port-forward-mysql;;
                7) $0 port-forward-web;;
                8) $0 connection-info; read -p "Press Enter to continue...";;
                9) $0 ssh;;
                10) $0 scale-be; read -p "Press Enter to continue...";;
                11) $0 restart-fe; read -p "Press Enter to continue...";;
                12) $0 restart-be; read -p "Press Enter to continue...";;
                13) $0 all-resources; read -p "Press Enter to continue...";;
                14) $0 kubeconfig; read -p "Press Enter to continue...";;
                *) echo "Invalid option";;
            esac
        done
        ;;
    *)
        echo "Usage: $0 {status|pods|services|fe-logs|be-logs|port-forward-mysql|port-forward-web|connection-info|ssh|scale-be|restart-fe|restart-be|all-resources|kubeconfig|menu}"
        exit 1
        ;;
esac
