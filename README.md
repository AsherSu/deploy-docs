# 中间件 Kubernetes 部署文档

这个仓库提供了常用中间件在 Kubernetes 环境下的部署配置和文档，包括单节点、主从架构和集群部署方式。

## 支持的中间件

### Redis
- [单节点部署](redis/single-node/) - 适用于开发环境
- [主从架构](redis/master-slave/) - 1 Master + 2 Slave，读写分离
- [集群部署](redis/cluster/) - 6 节点集群，高可用和数据分片

### MySQL  
- [单节点部署](mysql/single-node/) - 适用于开发环境
- [主从架构](mysql/master-slave/) - 1 Master + 2 Slave，读写分离
- [Galera 集群](mysql/cluster/) - 3 节点多主集群，高可用

### Nacos
- [单节点部署](nacos/single-node/) - 适用于开发环境
- [集群部署](nacos/cluster/) - 3 节点集群，高可用服务注册发现

### Kafka
- [单节点部署](kafka/single-node/) - 包含 Zookeeper + Kafka
- [集群部署](kafka/cluster/) - 3 节点 Zookeeper + 3 节点 Kafka 集群

## 快速开始

### 前置条件
- Kubernetes 集群 (v1.20+)
- kubectl 命令行工具
- 存储类 (StorageClass) 配置

### 部署步骤

1. **克隆仓库**
```bash
git clone https://github.com/AsherSu/deploy-docs.git
cd deploy-docs
```

2. **选择中间件**
```bash
# 例如部署 Redis 单节点
cd redis/single-node
kubectl apply -f redis-deployment.yaml
```

3. **验证部署**
```bash
kubectl get pods
kubectl get svc
```

4. **查看详细说明**
每个部署目录都包含详细的 README 文档，包含：
- 部署步骤
- 配置说明
- 测试方法
- 故障排除

## 架构对比

| 中间件 | 单节点 | 主从/集群 | 高可用 | 数据分片 | 适用场景 |
|--------|--------|-----------|--------|----------|----------|
| Redis 单节点 | ✅ | ❌ | ❌ | ❌ | 开发测试 |
| Redis 主从 | ❌ | ✅ | ⚠️ | ❌ | 读写分离 |
| Redis 集群 | ❌ | ✅ | ✅ | ✅ | 生产环境 |
| MySQL 单节点 | ✅ | ❌ | ❌ | ❌ | 开发测试 |
| MySQL 主从 | ❌ | ✅ | ⚠️ | ❌ | 读写分离 |
| MySQL Galera | ❌ | ✅ | ✅ | ❌ | 多主高可用 |
| Nacos 单节点 | ✅ | ❌ | ❌ | ❌ | 开发测试 |
| Nacos 集群 | ❌ | ✅ | ✅ | ❌ | 生产环境 |
| Kafka 单节点 | ✅ | ❌ | ❌ | ❌ | 开发测试 |
| Kafka 集群 | ❌ | ✅ | ✅ | ✅ | 生产环境 |

## 配置特性

### 通用特性
- **持久化存储**: 使用 PersistentVolumeClaim
- **健康检查**: 配置 Liveness 和 Readiness 探针
- **资源限制**: 设置 CPU 和内存限制
- **安全配置**: 使用 Secret 管理密码
- **服务发现**: 通过 Service 提供稳定的网络访问

### 高可用特性
- **故障转移**: 自动检测和恢复故障节点
- **数据复制**: 多副本确保数据安全
- **负载均衡**: 支持读写分离和负载分担
- **滚动更新**: 支持零停机时间更新

## 监控和运维

### 日志查看
```bash
# 查看 Pod 日志
kubectl logs -f <pod-name>

# 查看所有相关 Pod 日志
kubectl logs -f -l app=<app-name>
```

### 健康检查
```bash
# 检查 Pod 状态
kubectl get pods -l app=<app-name>

# 查看 Pod 详细信息
kubectl describe pod <pod-name>

# 检查服务状态
kubectl get svc -l app=<app-name>
```

### 性能监控
```bash
# 查看资源使用情况
kubectl top pods -l app=<app-name>

# 查看节点资源
kubectl top nodes
```

## 存储配置

### 默认存储类
配置文件默认使用 `standard` 存储类，根据你的集群环境调整：

```bash
# 查看可用存储类
kubectl get storageclass

# 修改配置文件中的 storageClassName
sed -i 's/storageClassName: standard/storageClassName: <your-storage-class>/g' */*/**.yaml
```

**重要提示**: 如果部署时遇到 `pod has unbound immediate PersistentVolumeClaims` 错误，说明存储类配置有问题：

1. **检查集群是否有默认存储类**：如果有，可以删除配置文件中的 `storageClassName` 行
2. **使用正确的存储类名**：常见存储类名包括 `gp2`、`gp3`（AWS）、`standard`、`ssd`（GKE）、`managed-premium`（Azure）、`local-path`（K3s）
3. **参考具体部署文档**：每个中间件目录中都有针对性的存储配置说明

### 存储大小调整
根据实际需求调整存储大小：

```yaml
resources:
  requests:
    storage: 10Gi  # 根据需求调整
```

## 网络配置

### 服务访问
- **ClusterIP**: 集群内部访问
- **NodePort**: 集群外部访问（开发测试）
- **LoadBalancer**: 生产环境外部访问
- **Ingress**: HTTP/HTTPS 路由

### 端口映射
```bash
# 端口转发到本地
kubectl port-forward svc/<service-name> <local-port>:<service-port>

# 例如访问 Redis
kubectl port-forward svc/redis-service 6379:6379
```

## 安全建议

### 密码安全
- 修改默认密码
- 使用强密码策略
- 定期轮换密码
- 使用 Kubernetes Secret 管理密码

### 网络安全
- 使用 NetworkPolicy 限制网络访问
- 启用 TLS 加密
- 配置防火墙规则
- 限制服务暴露范围

### 访问控制
- 使用 RBAC 控制访问权限
- 配置 ServiceAccount
- 限制 Pod 权限
- 审计访问日志

## 备份策略

### 数据备份
```bash
# Redis 备份
kubectl exec -it <redis-pod> -- redis-cli --rdb /tmp/backup.rdb

# MySQL 备份
kubectl exec -it <mysql-pod> -- mysqldump -u root -p<password> --all-databases > backup.sql

# Nacos 配置备份
kubectl exec -it <nacos-pod> -- curl "http://localhost:8848/nacos/v1/cs/configs" > nacos-config.json
```

### 定期备份
建议使用 CronJob 执行定期备份：

```yaml
apiVersion: batch/v1
kind: CronJob
metadata:
  name: backup-job
spec:
  schedule: "0 2 * * *"  # 每天凌晨2点
  jobTemplate:
    spec:
      template:
        spec:
          containers:
          - name: backup
            image: backup-image
            command: ["/bin/backup.sh"]
```

## 故障排除

### 常见问题
1. **Pod 启动失败**: 检查资源限制和镜像拉取
2. **Pod 调度失败 (PVC 无法绑定)**: 检查存储类配置，参见存储配置章节
3. **服务连接失败**: 检查网络策略和服务配置
4. **数据丢失**: 检查存储配置和备份策略
5. **性能问题**: 调整资源限制和配置参数

### 诊断命令
```bash
# 查看事件
kubectl get events --sort-by=.metadata.creationTimestamp

# 检查资源使用
kubectl describe node <node-name>

# 网络诊断
kubectl exec -it <pod-name> -- nslookup <service-name>
```

## 版本说明

### 镜像版本
- Redis: 7.2-alpine
- MySQL: 8.0
- MariaDB (Galera): 10.11
- Nacos: v2.3.0
- Kafka: 7.4.0 (Confluent)
- Zookeeper: 7.4.0 (Confluent)

### 兼容性
- Kubernetes: 1.20+
- kubectl: 1.20+
- Helm: 3.0+ (可选)

## 贡献指南

欢迎提交 Issue 和 Pull Request 来改进这些部署配置。

### 提交规范
- 详细描述问题或改进点
- 提供测试结果
- 更新相关文档
- 遵循 Kubernetes 最佳实践

## 许可证

本项目采用 MIT 许可证。

## 联系方式

如有问题或建议，请通过 GitHub Issues 联系。
