# MySQL Galera 集群部署

## 概述
此配置部署一个 MySQL Galera 集群，包含 3 个节点的多主架构，提供高可用性、负载均衡和自动故障转移。

## 架构特点
- **多主架构**: 所有节点都可以处理读写操作
- **同步复制**: 数据在所有节点间同步复制
- **自动故障转移**: 节点故障时自动从集群中移除
- **数据一致性**: 强一致性保证

## 部署步骤

1. 应用配置文件：
```bash
kubectl apply -f mysql-galera-cluster.yaml
```

2. 验证部署状态：
```bash
# 检查 StatefulSet 状态
kubectl get statefulset mysql-galera

# 检查所有 Pod 状态
kubectl get pods -l app=mysql-galera

# 检查服务状态
kubectl get svc -l app=mysql-galera
```

3. 等待集群初始化完成：
```bash
# 查看第一个节点日志
kubectl logs -f mysql-galera-0

# 查看其他节点日志
kubectl logs -f mysql-galera-1
kubectl logs -f mysql-galera-2
```

## 验证集群状态

### 检查集群成员
```bash
# 连接到任意节点
kubectl exec -it mysql-galera-0 -- mysql -u root -pmysql_root_password123 -e "
SHOW STATUS LIKE 'wsrep_cluster_size';
SHOW STATUS LIKE 'wsrep_cluster_status';
SHOW STATUS LIKE 'wsrep_connected';
SHOW STATUS LIKE 'wsrep_ready';
"
```

### 检查节点状态
```bash
# 查看所有节点信息
kubectl exec -it mysql-galera-0 -- mysql -u root -pmysql_root_password123 -e "
SELECT * FROM information_schema.GLOBAL_STATUS WHERE VARIABLE_NAME LIKE 'wsrep_%';
"
```

### 测试数据同步
```bash
# 在第一个节点创建测试数据
kubectl exec -it mysql-galera-0 -- mysql -u root -pmysql_root_password123 -e "
USE myapp;
CREATE TABLE cluster_test (id INT PRIMARY KEY, node VARCHAR(20), created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP);
INSERT INTO cluster_test (id, node) VALUES (1, 'node-0');
"

# 在第二个节点验证数据
kubectl exec -it mysql-galera-1 -- mysql -u root -pmysql_root_password123 -e "
USE myapp;
INSERT INTO cluster_test (id, node) VALUES (2, 'node-1');
SELECT * FROM cluster_test;
"

# 在第三个节点验证数据
kubectl exec -it mysql-galera-2 -- mysql -u root -pmysql_root_password123 -e "
USE myapp;
INSERT INTO cluster_test (id, node) VALUES (3, 'node-2');
SELECT * FROM cluster_test;
"
```

## 负载均衡配置

### 使用 ProxySQL
```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: proxysql
spec:
  replicas: 1
  selector:
    matchLabels:
      app: proxysql
  template:
    metadata:
      labels:
        app: proxysql
    spec:
      containers:
      - name: proxysql
        image: proxysql/proxysql:2.5.0
        ports:
        - containerPort: 6032
        - containerPort: 6033
        volumeMounts:
        - name: proxysql-config
          mountPath: /etc/proxysql.cnf
          subPath: proxysql.cnf
      volumes:
      - name: proxysql-config
        configMap:
          name: proxysql-config
```

### 应用程序连接配置
```yaml
# 读写分离配置
spring:
  datasource:
    write:
      url: jdbc:mysql://mysql-galera-0.mysql-galera-service:3306/myapp?useSSL=false
      username: appuser
      password: mysql_user_password123
    read:
      url: jdbc:mysql://mysql-galera-read-service:3306/myapp?useSSL=false
      username: appuser
      password: mysql_user_password123
```

## 外部访问配置

```yaml
apiVersion: v1
kind: Service
metadata:
  name: mysql-galera-external
spec:
  type: LoadBalancer
  ports:
  - port: 3306
    targetPort: 3306
  selector:
    app: mysql-galera
```

## 集群维护

### 添加新节点
```bash
# 扩展 StatefulSet
kubectl patch statefulset mysql-galera -p '{"spec":{"replicas":4}}'

# 更新集群地址配置
kubectl patch configmap mysql-galera-config --patch '
{
  "data": {
    "galera.cnf": "..."  # 添加新节点地址
  }
}'
```

### 节点故障恢复
```bash
# 检查故障节点
kubectl exec -it mysql-galera-0 -- mysql -u root -pmysql_root_password123 -e "
SHOW STATUS LIKE 'wsrep_cluster_size';
"

# 强制重启故障节点
kubectl delete pod mysql-galera-<node-id>
```

### 集群分裂处理
```bash
# 检查集群状态
kubectl exec -it mysql-galera-0 -- mysql -u root -pmysql_root_password123 -e "
SHOW STATUS LIKE 'wsrep_cluster_status';
"

# 如果需要引导集群（仅在所有节点都停止时）
kubectl exec -it mysql-galera-0 -- bash -c "
echo 'safe_to_bootstrap: 1' > /var/lib/mysql/grastate.dat
"
```

## 备份和恢复

### 使用 XtraBackup
```bash
# 创建备份
kubectl exec -it mysql-galera-0 -- bash -c "
mariabackup --backup --target-dir=/tmp/backup --user=root --password=mysql_root_password123
"

# 准备备份
kubectl exec -it mysql-galera-0 -- bash -c "
mariabackup --prepare --target-dir=/tmp/backup
"
```

### 逻辑备份
```bash
# 全库备份
kubectl exec -it mysql-galera-0 -- mysqldump -u root -pmysql_root_password123 --all-databases --single-transaction > cluster-backup.sql
```

## 监控指标

### 关键监控指标
- `wsrep_cluster_size`: 集群节点数量
- `wsrep_cluster_status`: 集群状态
- `wsrep_connected`: 节点连接状态
- `wsrep_ready`: 节点就绪状态
- `wsrep_local_state_comment`: 节点本地状态
- `wsrep_flow_control_paused`: 流控状态

### Prometheus 监控配置
```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: mysql-exporter-config
data:
  my.cnf: |
    [client]
    user=exporter
    password=exporter_password
    host=mysql-galera-read-service
    port=3306
```

## 性能优化

### Galera 参数调优
```ini
# gcache 大小调整
wsrep_provider_options = "gcache.size=1G;gcache.page_size=256M"

# 并发复制线程
wsrep_slave_threads = 16

# 批量提交
wsrep_provider_options = "gcs.recv_q_hard_limit=1048576"
```

### InnoDB 参数调优
```ini
# 缓冲池大小（内存的 70-80%）
innodb_buffer_pool_size = 2G

# 自增锁模式（Galera 必须为 2）
innodb_autoinc_lock_mode = 2

# 提交策略
innodb_flush_log_at_trx_commit = 2
```

## 注意事项

1. **写入冲突**: 避免多节点同时写入相同数据
2. **锁等待**: 监控死锁和锁等待情况
3. **网络分区**: 确保节点间网络稳定
4. **资源配置**: 每个节点需要足够的内存和CPU
5. **版本一致**: 所有节点使用相同的 MariaDB 版本
6. **时间同步**: 确保所有节点时间同步
7. **防火墙**: 开放 Galera 通信端口 (4567, 4568, 4444)
8. **备份策略**: 定期备份，测试恢复过程