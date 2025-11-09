# DBeaver Connection Guide for Apache Doris

## Automatic Setup (Recommended)

The deployment script automatically sets up port forwarding. After running `./deploy.sh`, the ports are immediately available.

## Connection Details

### For DBeaver / MySQL Clients

**Connection Settings:**
```
Driver:   MySQL 8+ (or any MySQL driver)
Host:     localhost
Port:     9030
Database: (leave empty, or use 'demo_db' after creating)
Username: root
Password: doris123
```

**JDBC URL:**
```
jdbc:mysql://localhost:9030/
```

### For Web UI Access

Open your browser to:
```
http://localhost:8030
```

Login:
- Username: `admin` or `root`
- Password: `doris123`

## Port Forwarding Management

### Check Status
```bash
./port-forward.sh status
```

### Start Port Forwarding (if not already running)
```bash
./port-forward.sh start
```

### Stop Port Forwarding
```bash
./port-forward.sh stop
```

### Restart Port Forwarding
```bash
./port-forward.sh restart
```

## DBeaver Setup Steps

### Method 1: Standard MySQL Connection

1. Open DBeaver
2. Click "New Database Connection" or press `Ctrl+Shift+N`
3. Select **MySQL** from the database list
4. Click "Next"
5. Fill in the connection details:
   - **Server Host:** `localhost`
   - **Port:** `9030`
   - **Database:** (leave empty or enter `demo_db`)
   - **Username:** `root`
   - **Password:** `doris123`
6. Click "Test Connection" to verify
7. Click "Finish"

### Method 2: Using JDBC URL

1. Open DBeaver
2. Click "New Database Connection"
3. Select **MySQL**
4. Go to "Driver properties" tab
5. Set the URL to: `jdbc:mysql://localhost:9030/`
6. Set Username: `root`
7. Set Password: `doris123`
8. Click "Test Connection"
9. Click "Finish"

### Method 3: SSH Tunnel (Direct to Cluster)

If you want to bypass localhost port-forward and connect directly:

1. In DBeaver, create new MySQL connection
2. Go to **SSH** tab
3. Enable "Use SSH Tunnel"
4. SSH Settings:
   - **Host:** Get from `terraform output master_ip`
   - **Port:** `22`
   - **Username:** `cluster`
   - **Authentication:** Public Key
   - **Private Key:** Browse to `/home/arovinsky/hetzner/id_rsa`
5. Main Connection tab:
   - **Host:** `10.0.1.10` (master internal IP)
   - **Port:** `9030`
   - **Username:** `root`
   - **Password:** `doris123`
6. Test and finish

## Testing Your Connection

Once connected in DBeaver, try these queries:

```sql
-- Show databases
SHOW DATABASES;

-- Create a test database
CREATE DATABASE IF NOT EXISTS demo_db;

-- Use the database
USE demo_db;

-- Create a test table
CREATE TABLE test_users (
    id INT,
    name VARCHAR(50),
    email VARCHAR(100)
)
DUPLICATE KEY(id)
DISTRIBUTED BY HASH(id) BUCKETS 10;

-- Insert test data
INSERT INTO test_users VALUES 
(1, 'Alice', 'alice@example.com'),
(2, 'Bob', 'bob@example.com'),
(3, 'Charlie', 'charlie@example.com');

-- Query the data
SELECT * FROM test_users;
```

## Troubleshooting

### Cannot Connect to localhost:9030

**Check if port forwarding is active:**
```bash
./port-forward.sh status
```

**If not active, start it:**
```bash
./port-forward.sh start
```

**Check if ports are listening:**
```bash
netstat -tuln | grep -E "9030|8030"
```

### Port Forward Dies

Port forwards can sometimes die if the connection is interrupted. Restart them:
```bash
./port-forward.sh restart
```

### Connection Timeout

**Check Doris pods are running:**
```bash
export KUBECONFIG=./kubeconfig
kubectl get pods -n doris
```

All pods should be in "Running" status.

**Check Doris FE service:**
```bash
kubectl get svc -n doris doris-fe
```

### Wrong Password

The default password is set in `doris-values.yaml`:
- Username: `root`
- Password: `doris123`

If you changed it, use your custom password.

## Advanced: NodePort Access (Optional)

If you want to expose Doris directly without port forwarding, you can modify the service to use NodePort:

```bash
kubectl patch svc doris-fe -n doris -p '{"spec":{"type":"NodePort"}}'
```

Then get the NodePort:
```bash
kubectl get svc -n doris doris-fe
```

Connect using:
- Host: `<master_ip>`
- Port: `<NodePort>` (usually 30000-32767 range)

## Security Notes

**For Production:**

1. Change the default password in `doris-values.yaml` before deployment
2. Use strong passwords
3. Consider using SSH tunnels instead of direct exposure
4. Enable Doris authentication and user management
5. Use TLS/SSL for connections

**Current Setup (Development):**
- Default password: `doris123`
- No SSL/TLS enabled
- Root user has full access
- Suitable for testing and development only

## Quick Reference Card

```
╔════════════════════════════════════════════════════════════╗
║           Apache Doris Connection Quick Reference         ║
╠════════════════════════════════════════════════════════════╣
║ MySQL Protocol (DBeaver/CLI)                              ║
║   Host:     localhost                                      ║
║   Port:     9030                                           ║
║   User:     root                                           ║
║   Pass:     doris123                                       ║
╠════════════════════════════════════════════════════════════╣
║ Web UI                                                     ║
║   URL:      http://localhost:8030                          ║
║   User:     root                                           ║
║   Pass:     doris123                                       ║
╠════════════════════════════════════════════════════════════╣
║ Port Forward Management                                    ║
║   Start:    ./port-forward.sh start                        ║
║   Stop:     ./port-forward.sh stop                         ║
║   Status:   ./port-forward.sh status                       ║
╠════════════════════════════════════════════════════════════╣
║ MySQL CLI Connection                                       ║
║   mysql -h 127.0.0.1 -P 9030 -u root -pdoris123           ║
╚════════════════════════════════════════════════════════════╝
```

## Additional Resources

- **Apache Doris Documentation:** https://doris.apache.org/docs/
- **SQL Reference:** See `doris-examples.sql` in this directory
- **Cluster Operations:** Run `./doris-helper.sh` for interactive menu
- **Troubleshooting:** Check `README.md` for detailed guides
