# Redis 集群部署

## 概述
此配置部署一个 Redis 集群，包含 6 个节点（3 个 Master + 3 个 Slave），提供高可用性、数据分片和故障转移能力。

## 架构说明
- **节点数量**: 6 个节点 (3 Master + 3 Slave)
- **数据分片**: 数据自动分布在 3 个 Master 节点上
- **高可用**: 每个 Master 都有一个 Slave 作为备份
- **故障转移**: 自动故障检测和主从切换

## 部署步骤

1. 部署 Redis 集群节点：
```bash
kubectl apply -f redis-cluster-statefulset.yaml
```

2. 等待所有 Pod 启动：
```bash
kubectl get pods -l app=redis-cluster -w
```

3. 初始化集群：
```bash
kubectl apply -f redis-cluster-init.yaml
```

4. 检查初始化任务状态：
```bash
kubectl get jobs redis-cluster-init
kubectl logs job/redis-cluster-init
```

## 验证部署

### 检查集群状态
```bash
# 获取第一个节点的 IP
POD_NAME=$(kubectl get pods -l app=redis-cluster -o jsonpath='{.items[0].metadata.name}')

# 查看集群节点信息
kubectl exec -it $POD_NAME -- redis-cli -a redis_cluster_password123 cluster nodes

# 查看集群信息
kubectl exec -it $POD_NAME -- redis-cli -a redis_cluster_password123 cluster info
```

### 测试数据操作
```bash
# 连接到集群（启用集群模式）
kubectl exec -it $POD_NAME -- redis-cli -c -a redis_cluster_password123

# 在 Redis CLI 中测试
127.0.0.1:6379> set key1 "value1"
127.0.0.1:6379> set key2 "value2" 
127.0.0.1:6379> get key1
127.0.0.1:6379> get key2
```

## 外部访问

创建 NodePort 或 LoadBalancer 服务：

```yaml
apiVersion: v1
kind: Service
metadata:
  name: redis-cluster-external
  namespace: default
spec:
  type: NodePort
  ports:
  - port: 6379
    targetPort: 6379
    nodePort: 30379
  selector:
    app: redis-cluster
```

## 配置特点

- **StatefulSet**: 确保节点有固定的网络标识
- **Headless Service**: 支持集群内节点发现
- **持久化存储**: 每个节点 5Gi PVC
- **集群配置**: 启用集群模式和 gossip 协议
- **密码认证**: 集群内和客户端访问都需要密码

## 维护操作

### 扩展集群
```bash
# 增加新的 Master 节点
kubectl patch statefulset redis-cluster -p '{"spec":{"replicas":9}}'

# 重新分片数据
kubectl exec -it redis-cluster-0 -- redis-cli --cluster reshard <new-node-ip>:6379 -a redis_cluster_password123
```

### 故障恢复
```bash
# 检查故障节点
kubectl exec -it redis-cluster-0 -- redis-cli -a redis_cluster_password123 cluster nodes | grep fail

# 手动故障转移（如果需要）
kubectl exec -it <slave-pod> -- redis-cli -a redis_cluster_password123 cluster failover
```

## 注意事项

1. 确保至少有 3 个可用节点才能形成集群
2. 生产环境建议使用更强的密码
3. 监控集群健康状态和数据分布
4. 定期备份关键数据
5. 考虑网络分区问题
6. 适当调整 cluster-node-timeout 参数