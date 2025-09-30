# MySQL 主从架构部署

## 概述
此配置部署一个 MySQL 主从架构，包含 1 个 Master 节点和 2 个 Slave 节点，提供读写分离和数据冗余。

## 架构说明
- **Master 节点**: 负责所有写操作和数据持久化
- **Slave 节点**: 只读节点，自动从 Master 同步数据
- **GTID 复制**: 使用全局事务标识符确保数据一致性
- **读写分离**: 应用可以将读操作分发到 Slave 节点

## 部署步骤

1. 应用密钥配置：
```bash
kubectl apply -f mysql-secret.yaml
```

2. 部署 Master 节点：
```bash
kubectl apply -f mysql-master.yaml
```

3. 等待 Master 完全启动后，部署 Slave 节点：
```bash
kubectl apply -f mysql-slave.yaml
```

4. 验证部署：
```bash
# 检查所有 Pod 状态
kubectl get pods -l app=mysql

# 检查服务状态
kubectl get svc -l app=mysql
```

## 验证主从复制

### 检查 Master 状态
```bash
kubectl exec -it $(kubectl get pod -l role=master -o jsonpath='{.items[0].metadata.name}') -- mysql -u root -pmysql_root_password123 -e "SHOW MASTER STATUS\G"
```

### 检查 Slave 状态
```bash
kubectl exec -it $(kubectl get pod -l role=slave -o jsonpath='{.items[0].metadata.name}') -- mysql -u root -pmysql_root_password123 -e "SHOW REPLICA STATUS\G"
```

### 测试数据同步
```bash
# 在 Master 上创建测试数据
kubectl exec -it $(kubectl get pod -l role=master -o jsonpath='{.items[0].metadata.name}') -- mysql -u root -pmysql_root_password123 -e "
USE myapp;
CREATE TABLE test_sync (id INT PRIMARY KEY, name VARCHAR(50));
INSERT INTO test_sync VALUES (1, 'test data');
"

# 在 Slave 上验证数据
kubectl exec -it $(kubectl get pod -l role=slave -o jsonpath='{.items[0].metadata.name}') -- mysql -u root -pmysql_root_password123 -e "
USE myapp;
SELECT * FROM test_sync;
"
```

## 外部访问配置

### 读写分离服务
```yaml
# Master 服务（写操作）
apiVersion: v1
kind: Service
metadata:
  name: mysql-write-service
spec:
  type: NodePort
  ports:
  - port: 3306
    nodePort: 30306
  selector:
    app: mysql
    role: master

---
# Slave 服务（读操作）
apiVersion: v1
kind: Service
metadata:
  name: mysql-read-service
spec:
  type: NodePort
  ports:
  - port: 3306
    nodePort: 30307
  selector:
    app: mysql
    role: slave
```

## 应用程序配置示例

### 数据源配置 (Spring Boot)
```yaml
spring:
  datasource:
    write:
      url: jdbc:mysql://mysql-master-service:3306/myapp?useSSL=false&serverTimezone=UTC
      username: appuser
      password: mysql_user_password123
    read:
      url: jdbc:mysql://mysql-slave-service:3306/myapp?useSSL=false&serverTimezone=UTC
      username: appuser
      password: mysql_user_password123
```

## 配置特点

- **GTID 复制**: 自动故障转移和一致性保证
- **只读模式**: Slave 节点强制只读
- **自动初始化**: Slave 自动连接到 Master 并开始复制
- **健康检查**: 完整的存活和就绪探针
- **资源优化**: Master 和 Slave 使用不同的资源配置

## 故障处理

### 主从同步中断
```bash
# 检查复制状态
kubectl exec -it <slave-pod> -- mysql -u root -pmysql_root_password123 -e "SHOW REPLICA STATUS\G"

# 重新启动复制
kubectl exec -it <slave-pod> -- mysql -u root -pmysql_root_password123 -e "STOP REPLICA; START REPLICA;"
```

### Master 故障转移
```bash
# 提升 Slave 为 Master（手动操作）
kubectl exec -it <slave-pod> -- mysql -u root -pmysql_root_password123 -e "
STOP REPLICA;
RESET REPLICA ALL;
SET GLOBAL read_only = 0;
SET GLOBAL super_read_only = 0;
"
```

## 监控建议

1. 监控复制延迟：`Seconds_Behind_Source`
2. 监控二进制日志大小和清理
3. 监控磁盘空间使用
4. 设置复制中断告警
5. 定期检查数据一致性

## 注意事项

1. 确保 Master 节点先于 Slave 节点启动
2. 生产环境建议为 Slave 也配置持久化存储
3. 定期备份 Master 节点数据
4. 监控主从延迟，避免读到过期数据
5. 考虑使用连接池优化性能
6. 适当配置 MySQL 参数以匹配硬件资源