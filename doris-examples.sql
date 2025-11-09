-- Apache Doris - Getting Started SQL Examples
-- Connect using: mysql -h 127.0.0.1 -P 9030 -u root -p
-- (After port-forwarding: kubectl port-forward -n doris svc/doris-fe 9030:9030)

-- =====================================
-- 1. SHOW CLUSTER STATUS
-- =====================================

-- Show all frontends
SHOW FRONTENDS\G

-- Show all backends
SHOW BACKENDS\G

-- Show cluster configuration
SHOW PROC '/cluster_balance';

-- =====================================
-- 2. CREATE DATABASE AND TABLE
-- =====================================

-- Create a database
CREATE DATABASE IF NOT EXISTS demo;

-- Use the database
USE demo;

-- Create a simple table
CREATE TABLE users (
    user_id BIGINT NOT NULL,
    username VARCHAR(50) NOT NULL,
    email VARCHAR(100),
    age INT,
    created_at DATETIME,
    balance DECIMAL(10, 2)
)
DUPLICATE KEY(user_id)
DISTRIBUTED BY HASH(user_id) BUCKETS 10
PROPERTIES (
    "replication_num" = "3"
);

-- Create an aggregate table (for analytics)
CREATE TABLE user_stats (
    date DATE NOT NULL,
    user_id BIGINT NOT NULL,
    page_views BIGINT SUM DEFAULT "0",
    total_spend DECIMAL(10, 2) SUM DEFAULT "0.00",
    last_login DATETIME REPLACE
)
AGGREGATE KEY(date, user_id)
DISTRIBUTED BY HASH(user_id) BUCKETS 10
PROPERTIES (
    "replication_num" = "3"
);

-- Create a unique key table (for updates)
CREATE TABLE products (
    product_id BIGINT NOT NULL,
    product_name VARCHAR(200),
    category VARCHAR(50),
    price DECIMAL(10, 2),
    stock INT,
    updated_at DATETIME
)
UNIQUE KEY(product_id)
DISTRIBUTED BY HASH(product_id) BUCKETS 10
PROPERTIES (
    "replication_num" = "3"
);

-- =====================================
-- 3. INSERT DATA
-- =====================================

-- Insert single row
INSERT INTO users VALUES 
(1, 'alice', 'alice@example.com', 28, '2024-01-15 10:00:00', 1500.50);

-- Insert multiple rows
INSERT INTO users VALUES 
(2, 'bob', 'bob@example.com', 32, '2024-01-16 11:30:00', 2300.00),
(3, 'charlie', 'charlie@example.com', 25, '2024-01-17 09:15:00', 850.75),
(4, 'diana', 'diana@example.com', 29, '2024-01-18 14:20:00', 3200.00),
(5, 'eve', 'eve@example.com', 31, '2024-01-19 16:45:00', 1200.25);

-- Insert with SELECT
INSERT INTO user_stats (date, user_id, page_views, total_spend, last_login)
SELECT 
    CURDATE() as date,
    user_id,
    100 as page_views,
    balance as total_spend,
    created_at as last_login
FROM users;

-- =====================================
-- 4. QUERY DATA
-- =====================================

-- Simple select
SELECT * FROM users;

-- With WHERE clause
SELECT * FROM users WHERE age > 28;

-- Aggregate query
SELECT 
    COUNT(*) as total_users,
    AVG(age) as avg_age,
    SUM(balance) as total_balance
FROM users;

-- Join query
SELECT 
    u.username,
    u.email,
    s.page_views,
    s.total_spend
FROM users u
JOIN user_stats s ON u.user_id = s.user_id;

-- Window function
SELECT 
    username,
    balance,
    RANK() OVER (ORDER BY balance DESC) as balance_rank
FROM users;

-- =====================================
-- 5. UPDATE AND DELETE (for UNIQUE KEY tables)
-- =====================================

-- Insert products
INSERT INTO products VALUES 
(101, 'Laptop', 'Electronics', 999.99, 50, NOW()),
(102, 'Mouse', 'Electronics', 29.99, 200, NOW()),
(103, 'Keyboard', 'Electronics', 79.99, 150, NOW());

-- Update (for UNIQUE KEY tables, insert with same key overwrites)
INSERT INTO products VALUES 
(101, 'Laptop Pro', 'Electronics', 1299.99, 45, NOW());

-- Verify update
SELECT * FROM products WHERE product_id = 101;

-- Delete data
DELETE FROM products WHERE product_id = 102;

-- =====================================
-- 6. STREAM LOAD (for bulk data import)
-- =====================================

-- Stream load is done via HTTP API, not SQL
-- Example curl command (run from terminal, not in MySQL client):
/*
curl --location-trusted -u root:doris123 \
    -H "label:test_load_1" \
    -H "column_separator:," \
    -T data.csv \
    http://doris-fe:8030/api/demo/users/_stream_load
*/

-- =====================================
-- 7. CREATE MATERIALIZED VIEW
-- =====================================

-- Create materialized view for faster queries
CREATE MATERIALIZED VIEW user_balance_mv AS
SELECT 
    user_id,
    username,
    balance
FROM users;

-- Show materialized views
SHOW ALTER TABLE MATERIALIZED VIEW FROM demo;

-- =====================================
-- 8. PARTITION MANAGEMENT
-- =====================================

-- Create partitioned table
CREATE TABLE events (
    event_id BIGINT,
    event_type VARCHAR(50),
    user_id BIGINT,
    event_time DATETIME
)
DUPLICATE KEY(event_id)
PARTITION BY RANGE(event_time) (
    PARTITION p20240101 VALUES LESS THAN ("2024-02-01"),
    PARTITION p20240201 VALUES LESS THAN ("2024-03-01"),
    PARTITION p20240301 VALUES LESS THAN ("2024-04-01")
)
DISTRIBUTED BY HASH(event_id) BUCKETS 10
PROPERTIES (
    "replication_num" = "3"
);

-- Add new partition
ALTER TABLE events ADD PARTITION p20240401 VALUES LESS THAN ("2024-05-01");

-- Drop old partition
ALTER TABLE events DROP PARTITION p20240101;

-- Show partitions
SHOW PARTITIONS FROM events;

-- =====================================
-- 9. USER MANAGEMENT
-- =====================================

-- Create new user
CREATE USER 'analyst'@'%' IDENTIFIED BY 'password123';

-- Grant privileges
GRANT SELECT_PRIV ON demo.* TO 'analyst'@'%';

-- Show grants
SHOW GRANTS FOR 'analyst'@'%';

-- Revoke privileges
REVOKE SELECT_PRIV ON demo.* FROM 'analyst'@'%';

-- Drop user
DROP USER 'analyst'@'%';

-- =====================================
-- 10. MONITORING AND MAINTENANCE
-- =====================================

-- Show table schema
DESC users;
SHOW CREATE TABLE users;

-- Show table size
SHOW DATA FROM demo.users;

-- Show backends load
SHOW PROC '/backends';

-- Show query statistics
SHOW QUERY STATS;

-- Show running queries
SHOW PROCESSLIST;

-- Kill a query
KILL QUERY <query_id>;

-- Analyze table (update statistics)
ANALYZE TABLE users;

-- =====================================
-- 11. BACKUP AND RESTORE
-- =====================================

-- Create repository (requires configured storage backend)
CREATE REPOSITORY demo_repo
WITH S3
ON LOCATION "s3://bucket/path"
PROPERTIES (
    "s3.endpoint" = "s3.amazonaws.com",
    "s3.access_key" = "your_access_key",
    "s3.secret_key" = "your_secret_key"
);

-- Backup database
BACKUP SNAPSHOT demo.snapshot_20241107
TO demo_repo
ON (users, user_stats)
PROPERTIES ("type" = "full");

-- Show backup status
SHOW BACKUP FROM demo;

-- Restore from backup
RESTORE SNAPSHOT demo.snapshot_20241107
FROM demo_repo
ON (users, user_stats)
PROPERTIES ("backup_timestamp" = "2024-11-07-12-00-00");

-- =====================================
-- 12. CLEANUP
-- =====================================

-- Drop table
DROP TABLE IF EXISTS events;

-- Drop database
-- DROP DATABASE IF EXISTS demo;
