# Redis 单节点部署

## 概述
此配置部署一个单节点的 Redis 实例，适用于开发环境或小规模应用。

## 部署步骤

1. 应用配置文件：
```bash
kubectl apply -f redis-deployment.yaml
```

2. 验证部署：
```bash
# 检查 Pod 状态
kubectl get pods -l app=redis

# 检查服务状态
kubectl get svc redis-service

# 检查 PVC 状态
kubectl get pvc redis-pvc
```

3. 测试连接：
```bash
# 获取 Redis 密码
REDIS_PASSWORD=$(kubectl get secret redis-secret -o jsonpath="{.data.password}" | base64 --decode)

# 端口转发
kubectl port-forward svc/redis-service 6379:6379

# 在另一个终端测试连接
redis-cli -a $REDIS_PASSWORD ping
```

## 配置说明

- **镜像**: redis:7.2-alpine
- **持久化**: 启用 AOF (Append Only File)
- **存储**: 5Gi PVC
- **密码认证**: 通过 Secret 管理
- **资源限制**: 512Mi 内存, 500m CPU

## 注意事项

1. 修改 `storageClassName` 以匹配你的集群存储类
2. 生产环境建议使用更强的密码
3. 根据实际需求调整资源限制
4. 考虑添加网络策略限制访问