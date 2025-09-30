# Redis 主从架构部署

## 概述
此配置部署一个 Redis 主从架构，包含 1 个 Master 节点和 2 个 Slave 节点，提供读写分离和数据冗余。

## 架构说明
- **Master 节点**: 负责处理写操作和数据持久化
- **Slave 节点**: 只读节点，用于分担读取负载
- **数据同步**: Slave 节点自动从 Master 同步数据

## 部署步骤

1. 应用密钥配置：
```bash
kubectl apply -f redis-secret.yaml
```

2. 部署 Master 节点：
```bash
kubectl apply -f redis-master.yaml
```

3. 等待 Master 启动后，部署 Slave 节点：
```bash
kubectl apply -f redis-slave.yaml
```

4. 验证部署：
```bash
# 检查所有 Pod 状态
kubectl get pods -l app=redis

# 检查服务状态
kubectl get svc -l app=redis

# 验证主从关系
kubectl exec -it $(kubectl get pod -l role=master -o jsonpath='{.items[0].metadata.name}') -- redis-cli -a redis_password123 info replication
```

## 测试连接

### 测试写操作 (Master)
```bash
# 端口转发到 Master
kubectl port-forward svc/redis-master-service 6379:6379

# 写入数据
redis-cli -a redis_password123 set test_key "hello world"
```

### 测试读操作 (Slave)
```bash
# 端口转发到 Slave
kubectl port-forward svc/redis-slave-service 6380:6379

# 读取数据
redis-cli -p 6380 -a redis_password123 get test_key
```

## 配置特点

- **Master**: 持久化存储 (10Gi PVC)
- **Slave**: 临时存储 (emptyDir)
- **副本数**: 2 个 Slave 副本
- **只读模式**: Slave 节点配置为只读
- **密码认证**: Master 和 Slave 都需要密码认证

## 注意事项

1. 确保 Master 节点先于 Slave 节点启动
2. 生产环境建议为 Slave 也配置持久化存储
3. 考虑使用 StatefulSet 来保证启动顺序
4. 监控主从同步延迟
5. 配置适当的资源限制和请求