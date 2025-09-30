# Nacos 单节点部署

## 概述
此配置部署一个单节点的 Nacos 服务，使用 MySQL 作为数据存储，适用于开发环境或小规模应用。

## 前置条件
需要先部署 MySQL 服务，可以使用本项目中的 MySQL 单节点部署配置。

## 部署步骤

1. 确保 MySQL 服务已运行：
```bash
kubectl get svc mysql-service
```

2. 初始化 Nacos 数据库：
```bash
kubectl apply -f nacos-deployment.yaml
```

3. 等待初始化任务完成：
```bash
kubectl get jobs nacos-mysql-init
kubectl logs job/nacos-mysql-init
```

4. 验证部署：
```bash
# 检查 Pod 状态
kubectl get pods -l app=nacos

# 检查服务状态
kubectl get svc nacos-service
```

5. 访问 Nacos 控制台：
```bash
# 端口转发
kubectl port-forward svc/nacos-service 8848:8848

# 在浏览器访问: http://localhost:8848/nacos
# 默认用户名/密码: nacos/nacos
```

## 配置说明

- **镜像**: nacos/nacos-server:v2.3.0
- **运行模式**: standalone（单机模式）
- **数据存储**: MySQL
- **认证**: 启用 Nacos 认证
- **JVM 参数**: 512MB 堆内存

## 功能特性

### 服务注册与发现
- HTTP API: 端口 8848
- gRPC: 端口 9848（客户端）
- Raft: 端口 9849（集群通信）

### 配置管理
- 支持多环境配置
- 配置热更新
- 配置版本管理

### 认证安全
- 启用用户认证
- 自定义认证密钥
- 角色权限管理

## 使用示例

### 服务注册 (Java)
```java
@SpringBootApplication
@EnableDiscoveryClient
public class Application {
    public static void main(String[] args) {
        SpringApplication.run(Application.class, args);
    }
}
```

### 配置文件 (application.yml)
```yaml
spring:
  cloud:
    nacos:
      discovery:
        server-addr: nacos-service:8848
        username: nacos
        password: nacos
      config:
        server-addr: nacos-service:8848
        username: nacos
        password: nacos
        file-extension: yaml
```

### 配置管理 API
```bash
# 发布配置
curl -X POST 'http://localhost:8848/nacos/v1/cs/configs' \
  -d 'dataId=example.yaml&group=DEFAULT_GROUP&content=test.value=hello'

# 获取配置
curl 'http://localhost:8848/nacos/v1/cs/configs?dataId=example.yaml&group=DEFAULT_GROUP'
```

### 服务注册 API
```bash
# 注册服务实例
curl -X POST 'http://localhost:8848/nacos/v1/ns/instance' \
  -d 'serviceName=example-service&ip=192.168.1.100&port=8080'

# 查询服务实例
curl 'http://localhost:8848/nacos/v1/ns/instance/list?serviceName=example-service'
```

## 数据持久化

- **数据目录**: /home/nacos/data (5Gi PVC)
- **日志目录**: /home/nacos/logs (2Gi PVC)
- **数据库**: MySQL nacos 数据库

## 监控和日志

### 健康检查
```bash
# 健康状态
curl http://localhost:8848/nacos/actuator/health

# 指标监控
curl http://localhost:8848/nacos/actuator/prometheus
```

### 日志查看
```bash
# 查看容器日志
kubectl logs -f $(kubectl get pod -l app=nacos -o jsonpath='{.items[0].metadata.name}')

# 查看 Nacos 应用日志
kubectl exec -it $(kubectl get pod -l app=nacos -o jsonpath='{.items[0].metadata.name}') -- tail -f /home/nacos/logs/nacos.log
```

## 常见问题

### 1. Nacos 启动失败
检查 MySQL 连接和数据库初始化：
```bash
kubectl logs $(kubectl get pod -l app=nacos -o jsonpath='{.items[0].metadata.name}')
```

### 2. 无法访问控制台
确认端口转发和防火墙设置：
```bash
kubectl port-forward svc/nacos-service 8848:8848
```

### 3. 服务注册失败
检查客户端配置和网络连通性。

## 注意事项

1. 生产环境建议使用更强的认证密钥
2. 根据实际负载调整 JVM 参数
3. 定期备份 MySQL 中的 Nacos 数据
4. 监控 Nacos 服务状态和性能指标
5. 考虑使用 Ingress 暴露服务到集群外部