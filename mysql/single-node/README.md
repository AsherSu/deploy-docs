# MySQL 单节点部署

## 概述
此配置部署一个单节点的 MySQL 8.0 实例，适用于开发环境或小型应用。

## 部署步骤

1. 应用配置文件：
```bash
kubectl apply -f mysql-deployment.yaml
```

2. 验证部署：
```bash
# 检查 Pod 状态
kubectl get pods -l app=mysql

# 检查服务状态
kubectl get svc mysql-service

# 检查 PVC 状态
kubectl get pvc mysql-pvc
```

3. 测试连接：
```bash
# 获取密码
ROOT_PASSWORD=$(kubectl get secret mysql-secret -o jsonpath="{.data.root-password}" | base64 --decode)
USER_PASSWORD=$(kubectl get secret mysql-secret -o jsonpath="{.data.user-password}" | base64 --decode)

# 端口转发
kubectl port-forward svc/mysql-service 3306:3306

# 在另一个终端测试连接
mysql -h 127.0.0.1 -u root -p$ROOT_PASSWORD
mysql -h 127.0.0.1 -u appuser -p$USER_PASSWORD myapp
```

## 配置说明

- **镜像**: mysql:8.0
- **存储**: 20Gi PVC
- **数据库**: 自动创建 `myapp` 数据库
- **用户**: root 用户 + appuser 应用用户
- **字符集**: utf8mb4
- **二进制日志**: 启用，保留 7 天

## 配置特性

### 性能优化
- InnoDB 缓冲池: 1GB
- 最大连接数: 200
- 慢查询日志: 启用（>2秒）

### 安全配置
- 密码通过 Secret 管理
- 独立的应用用户权限

### 监控和日志
- 错误日志: `/var/lib/mysql/error.log`
- 慢查询日志: `/var/lib/mysql/slow.log`
- 二进制日志: 用于数据恢复和复制

## 常用操作

### 数据备份
```bash
# 进入 MySQL Pod
kubectl exec -it $(kubectl get pod -l app=mysql -o jsonpath='{.items[0].metadata.name}') -- bash

# 全量备份
mysqldump -u root -p$MYSQL_ROOT_PASSWORD --all-databases > /tmp/backup.sql

# 单库备份
mysqldump -u root -p$MYSQL_ROOT_PASSWORD myapp > /tmp/myapp_backup.sql
```

### 数据恢复
```bash
# 恢复数据
mysql -u root -p$MYSQL_ROOT_PASSWORD < /tmp/backup.sql
```

### 查看状态
```bash
# 连接到 MySQL
kubectl exec -it $(kubectl get pod -l app=mysql -o jsonpath='{.items[0].metadata.name}') -- mysql -u root -p$MYSQL_ROOT_PASSWORD

# 在 MySQL 中执行
SHOW DATABASES;
SHOW PROCESSLIST;
SHOW ENGINE INNODB STATUS\G;
```

## 注意事项

1. 生产环境建议使用更强的密码
2. 根据实际需求调整内存配置
3. 定期备份数据
4. 监控磁盘空间使用情况
5. 考虑设置数据库连接池
6. 适当调整 `max_connections` 参数