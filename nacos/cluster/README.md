# Nacos 集群部署

## 概述
此配置部署一个 Nacos 集群，包含 3 个节点，使用 MySQL 作为数据存储，提供高可用的服务注册发现和配置管理服务。

## 架构特点
- **高可用**: 3 个节点确保服务连续性
- **数据一致性**: 使用 Raft 协议保证数据一致性
- **负载均衡**: 客户端可连接任意节点
- **故障转移**: 自动选举 Leader 节点

## 前置条件
需要先部署 MySQL 服务，可以使用本项目中的 MySQL 单节点或集群部署配置。

## 部署步骤

1. 确保 MySQL 服务已运行：
```bash
kubectl get svc mysql-service
```

2. 初始化 Nacos 数据库：
```bash
kubectl apply -f nacos-cluster.yaml
```

3. 等待初始化任务完成：
```bash
kubectl get jobs nacos-mysql-init
kubectl logs job/nacos-mysql-init
```

4. 验证集群部署：
```bash
# 检查 StatefulSet 状态
kubectl get statefulset nacos

# 检查所有 Pod 状态
kubectl get pods -l app=nacos

# 检查服务状态
kubectl get svc -l app=nacos
```

5. 等待所有节点启动：
```bash
# 查看启动日志
kubectl logs -f nacos-0
kubectl logs -f nacos-1
kubectl logs -f nacos-2
```

## 验证集群状态

### 访问 Nacos 控制台
```bash
# 端口转发到任意节点
kubectl port-forward svc/nacos-client-service 8848:8848

# 在浏览器访问: http://localhost:8848/nacos
# 默认用户名/密码: nacos/nacos
```

### 检查集群成员
```bash
# 通过 API 查看集群节点
curl "http://localhost:8848/nacos/v1/ns/operator/servers"

# 查看集群状态
curl "http://localhost:8848/nacos/v1/core/cluster/nodes"
```

### 验证服务注册发现
```bash
# 注册服务实例
curl -X POST 'http://localhost:8848/nacos/v1/ns/instance' \
  -d 'serviceName=test-service&ip=192.168.1.100&port=8080&clusterName=DEFAULT'

# 查询服务实例（从不同节点查询验证数据同步）
curl 'http://localhost:8848/nacos/v1/ns/instance/list?serviceName=test-service'

# 通过其他节点端口转发验证
kubectl port-forward nacos-1 8849:8848
curl 'http://localhost:8849/nacos/v1/ns/instance/list?serviceName=test-service'
```

### 验证配置管理
```bash
# 发布配置
curl -X POST 'http://localhost:8848/nacos/v1/cs/configs' \
  -d 'dataId=test.yaml&group=DEFAULT_GROUP&content=test.value=hello-cluster'

# 获取配置（从不同节点获取验证数据同步）
curl 'http://localhost:8848/nacos/v1/cs/configs?dataId=test.yaml&group=DEFAULT_GROUP'

# 通过其他节点验证
kubectl port-forward nacos-2 8850:8848
curl 'http://localhost:8850/nacos/v1/cs/configs?dataId=test.yaml&group=DEFAULT_GROUP'
```

## 外部访问配置

### LoadBalancer 服务
```yaml
apiVersion: v1
kind: Service
metadata:
  name: nacos-external
  namespace: default
spec:
  type: LoadBalancer
  ports:
  - port: 8848
    targetPort: 8848
    name: http
  selector:
    app: nacos
```

### Ingress 配置
```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: nacos-ingress
  annotations:
    nginx.ingress.kubernetes.io/upstream-hash-by: "$request_uri"
spec:
  rules:
  - host: nacos.example.com
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: nacos-client-service
            port:
              number: 8848
```

## 应用程序集成

### Java Spring Cloud 配置
```yaml
spring:
  cloud:
    nacos:
      discovery:
        server-addr: nacos-0.nacos-service:8848,nacos-1.nacos-service:8848,nacos-2.nacos-service:8848
        username: nacos
        password: nacos
        namespace: public
        group: DEFAULT_GROUP
      config:
        server-addr: nacos-0.nacos-service:8848,nacos-1.nacos-service:8848,nacos-2.nacos-service:8848
        username: nacos
        password: nacos
        namespace: public
        group: DEFAULT_GROUP
        file-extension: yaml
        refresh-enabled: true
```

### Go 客户端配置
```go
package main

import (
    "github.com/nacos-group/nacos-sdk-go/clients"
    "github.com/nacos-group/nacos-sdk-go/common/constant"
    "github.com/nacos-group/nacos-sdk-go/vo"
)

func main() {
    // 集群服务器配置
    sc := []constant.ServerConfig{
        {
            IpAddr: "nacos-0.nacos-service",
            Port:   8848,
        },
        {
            IpAddr: "nacos-1.nacos-service", 
            Port:   8848,
        },
        {
            IpAddr: "nacos-2.nacos-service",
            Port:   8848,
        },
    }

    // 客户端配置
    cc := constant.ClientConfig{
        NamespaceId:         "public",
        TimeoutMs:           5000,
        NotLoadCacheAtStart: true,
        LogDir:              "/tmp/nacos/log",
        CacheDir:            "/tmp/nacos/cache",
        LogLevel:            "debug",
        Username:            "nacos",
        Password:            "nacos",
    }

    // 创建服务发现客户端
    client, err := clients.NewNamingClient(
        vo.NacosClientParam{
            ClientConfig:  &cc,
            ServerConfigs: sc,
        },
    )
    
    // 创建配置管理客户端
    configClient, err := clients.NewConfigClient(
        vo.NacosClientParam{
            ClientConfig:  &cc,
            ServerConfigs: sc,
        },
    )
}
```

### Python 客户端配置
```python
import nacos

# 集群服务器地址
SERVER_ADDRESSES = [
    "nacos-0.nacos-service:8848",
    "nacos-1.nacos-service:8848", 
    "nacos-2.nacos-service:8848"
]

# 创建客户端
client = nacos.NacosClient(
    server_addresses=SERVER_ADDRESSES,
    namespace="public",
    username="nacos",
    password="nacos"
)

# 注册服务
client.add_naming_instance(
    service_name="python-service",
    ip="192.168.1.100",
    port=8080,
    cluster_name="DEFAULT"
)

# 获取配置
data_id = "config.yaml"
group = "DEFAULT_GROUP"
config = client.get_config(data_id, group)
```

## 集群管理

### 查看集群状态
```bash
# 进入任意 Nacos 容器
kubectl exec -it nacos-0 -- bash

# 查看集群成员
curl "http://localhost:8848/nacos/v1/core/cluster/nodes"

# 查看 Leader 信息
curl "http://localhost:8848/nacos/v1/ns/raft/state"
```

### 节点故障测试
```bash
# 停止一个节点
kubectl delete pod nacos-1

# 检查集群状态（应显示 2 个健康节点）
curl "http://localhost:8848/nacos/v1/core/cluster/nodes"

# 验证服务仍然可用
curl 'http://localhost:8848/nacos/v1/ns/instance/list?serviceName=test-service'
```

### 扩展集群
```bash
# 扩展到 5 个节点
kubectl patch statefulset nacos -p '{"spec":{"replicas":5}}'

# 等待新节点加入集群
kubectl get pods -l app=nacos -w

# 验证集群成员数量
curl "http://localhost:8848/nacos/v1/core/cluster/nodes" | jq '.data | length'
```

## 监控和日志

### 健康检查
```bash
# 检查应用健康状态
curl "http://localhost:8848/nacos/actuator/health"

# 检查指标
curl "http://localhost:8848/nacos/actuator/prometheus"
```

### 日志查看
```bash
# 查看容器日志
kubectl logs -f nacos-0

# 查看 Nacos 应用日志
kubectl exec -it nacos-0 -- tail -f /home/nacos/logs/nacos.log

# 查看集群日志
kubectl exec -it nacos-0 -- tail -f /home/nacos/logs/nacos-cluster.log
```

### Prometheus 监控配置
```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: prometheus-nacos-config
data:
  nacos.yml: |
    global:
      scrape_interval: 15s
    scrape_configs:
    - job_name: 'nacos'
      static_configs:
      - targets: ['nacos-0.nacos-service:8848', 'nacos-1.nacos-service:8848', 'nacos-2.nacos-service:8848']
      metrics_path: '/nacos/actuator/prometheus'
      scrape_interval: 30s
```

## 数据备份和恢复

### 配置数据备份
```bash
# 导出所有配置
kubectl exec -it nacos-0 -- bash -c "
curl 'http://localhost:8848/nacos/v1/cs/configs?search=accurate&pageNo=1&pageSize=200' > /tmp/nacos-config-backup.json
"

# 复制备份文件到本地
kubectl cp nacos-0:/tmp/nacos-config-backup.json ./nacos-config-backup.json
```

### MySQL 数据备份
```bash
# 备份 Nacos 数据库
kubectl exec -it mysql-0 -- mysqldump -u nacos -pnacos_password123 nacos > nacos-db-backup.sql
```

### 配置恢复
```bash
# 通过 API 恢复配置（示例脚本）
#!/bin/bash
while IFS= read -r line; do
  dataId=$(echo $line | jq -r '.dataId')
  group=$(echo $line | jq -r '.group') 
  content=$(echo $line | jq -r '.content')
  
  curl -X POST 'http://localhost:8848/nacos/v1/cs/configs' \
    -d "dataId=$dataId&group=$group&content=$content"
done < configs.json
```

## 性能优化

### JVM 参数调优
```yaml
env:
- name: JVM_XMS
  value: "2g"
- name: JVM_XMX  
  value: "2g"
- name: JVM_XMN
  value: "1g"
- name: JAVA_OPT_EXT
  value: "-server -Xss512k -XX:+UseG1GC -XX:MaxGCPauseMillis=200"
```

### 数据库连接池优化
```yaml
env:
- name: MYSQL_SERVICE_DB_PARAM
  value: "characterEncoding=utf8&connectTimeout=10000&socketTimeout=30000&autoReconnect=true&useSSL=false&allowPublicKeyRetrieval=true"
```

### 集群参数调优
```yaml
env:
- name: NACOS_CONFIG_CACHE_ENABLE
  value: "true"
- name: NACOS_NAMING_CACHE_ENABLE
  value: "true"  
- name: NACOS_SYNC_TIMEOUT
  value: "3000"
```

## 安全配置

### 启用 HTTPS
```yaml
env:
- name: NACOS_SERVER_PORT
  value: "8443"
- name: NACOS_SERVER_HTTPS_PORT  
  value: "8443"
- name: NACOS_SSL_ENABLE
  value: "true"
volumeMounts:
- name: ssl-certs
  mountPath: /home/nacos/cert
```

### 访问控制
```bash
# 创建用户
curl -X POST 'http://localhost:8848/nacos/v1/auth/users' \
  -d 'username=myuser&password=mypassword'

# 创建角色  
curl -X POST 'http://localhost:8848/nacos/v1/auth/roles' \
  -d 'role=myrole&username=myuser'

# 授权权限
curl -X POST 'http://localhost:8848/nacos/v1/auth/permissions' \
  -d 'role=myrole&resource=*&action=*'
```

## 故障排除

### 常见问题
1. **集群启动失败**: 检查 MySQL 连接和数据库初始化
2. **节点无法加入集群**: 检查网络连通性和 DNS 解析
3. **数据不同步**: 检查 Raft 协议状态和网络延迟
4. **性能问题**: 调整 JVM 参数和数据库连接池

### 日志分析
```bash
# 检查启动错误
kubectl logs nacos-0 | grep ERROR

# 检查集群状态
kubectl exec -it nacos-0 -- grep "cluster" /home/nacos/logs/nacos.log

# 检查数据库连接
kubectl exec -it nacos-0 -- grep "mysql" /home/nacos/logs/nacos.log
```

## 注意事项

1. **资源配置**: 每个节点建议至少 2GB 内存
2. **网络延迟**: 集群节点间延迟应小于 100ms
3. **时间同步**: 确保所有节点时间同步
4. **数据库性能**: MySQL 需要足够的连接数和性能
5. **版本兼容**: 客户端和服务端版本要兼容
6. **安全配置**: 生产环境必须修改默认密码
7. **监控告警**: 设置集群状态和性能监控
8. **备份策略**: 定期备份配置和数据库数据