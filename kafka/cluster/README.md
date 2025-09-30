# Kafka 集群部署 (KRaft 模式)

## 概述
此配置部署一个基于 KRaft 模式的 Kafka 集群，包含 3 个 Kafka 节点，每个节点同时充当 Broker 和 Controller，提供高可用性、数据分片和故障转移能力。KRaft 模式是 Kafka 的新架构，无需依赖 Zookeeper。

## 架构组件
- **Kafka 集群**: 3 个节点，每个节点同时运行 Broker 和 Controller 角色
- **KRaft 控制器**: 内置的元数据管理，替代 Zookeeper
- **高可用性**: 支持节点故障自动恢复
- **数据复制**: 默认 3 副本确保数据安全

## 部署步骤

1. 应用配置文件：
```bash
kubectl apply -f kafka-cluster.yaml
```

2. 验证 Kafka 集群：
```bash
# 检查 Kafka 状态
kubectl get pods -l app=kafka

# 查看 Kafka 启动日志
kubectl logs -f kafka-0
```

3. 验证集群功能：
```bash
# 进入 Kafka 容器
kubectl exec -it kafka-0 -- bash

# 创建测试主题
kafka-topics --bootstrap-server kafka-0.kafka-service:9092 --create --topic test-cluster --partitions 6 --replication-factor 3

# 查看主题详情
kafka-topics --bootstrap-server kafka-0.kafka-service:9092 --describe --topic test-cluster
```

## 存储配置故障排除

### Pod 调度失败 - PVC 无法绑定

如果遇到以下错误：
```
Warning FailedScheduling pod has unbound immediate PersistentVolumeClaims
```

这表示存储类配置问题，解决方法：

**快速诊断**: 运行诊断脚本自动检查和修复
```bash
# 运行存储类诊断脚本
./fix-storage-class.sh
```

**手动排查步骤**:

#### 方法 1: 检查并使用集群的默认存储类
```bash
# 查看可用的存储类
kubectl get storageclass

# 查看默认存储类（带有 (default) 标记）
kubectl get storageclass -o wide
```

如果有默认存储类，在 `kafka-cluster.yaml` 中删除或注释 `storageClassName` 行：
```yaml
# 注释掉或删除这行让 Kubernetes 使用默认存储类
# storageClassName: standard
```

#### 方法 2: 指定正确的存储类
```bash
# 修改 kafka-cluster.yaml 中的存储类名称
sed -i 's/# storageClassName: standard/storageClassName: <your-storage-class>/g' kafka-cluster.yaml

# 常见的存储类名称示例：
# - gp2, gp3 (AWS EKS)
# - standard, ssd (GKE)
# - managed-premium (Azure AKS)
# - local-path (K3s, kind)
# - hostpath (minikube)
```

#### 方法 3: 创建本地存储类（开发环境）
```yaml
# 创建 local-storage-class.yaml
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: local-storage
provisioner: kubernetes.io/no-provisioner
volumeBindingMode: WaitForFirstConsumer
---
# 然后应用
kubectl apply -f local-storage-class.yaml

# 修改 kafka-cluster.yaml 使用 local-storage
storageClassName: local-storage
```

#### 方法 4: 手动创建 PV（高级用户）
```yaml
# 为每个 Kafka 节点创建 PV
apiVersion: v1
kind: PersistentVolume
metadata:
  name: kafka-data-kafka-0
spec:
  capacity:
    storage: 20Gi
  accessModes:
    - ReadWriteOnce
  persistentVolumeReclaimPolicy: Retain
  hostPath:
    path: /data/kafka-0
```

#### 更多配置示例
更多存储配置示例请参考 [kafka-cluster-examples.yaml](kafka-cluster-examples.yaml) 文件，包含：
- AWS EKS 配置
- Google GKE 配置
- Azure AKS 配置
- 本地开发环境配置
- 自定义存储类创建

## 集群测试

### 1. 生产和消费测试
```bash
# 在第一个终端启动生产者
kubectl exec -it kafka-0 -- kafka-console-producer --bootstrap-server kafka-0.kafka-service:9092 --topic test-cluster

# 在第二个终端启动消费者
kubectl exec -it kafka-1 -- kafka-console-consumer --bootstrap-server kafka-1.kafka-service:9092 --topic test-cluster --from-beginning
```

### 2. 故障转移测试
```bash
# 删除一个 Kafka 节点测试故障转移
kubectl delete pod kafka-1

# 查看主题状态（应该仍然可用）
kubectl exec -it kafka-0 -- kafka-topics --bootstrap-server kafka-0.kafka-service:9092 --describe --topic test-cluster

# 验证数据仍然可以生产和消费
kubectl exec -it kafka-0 -- kafka-console-producer --bootstrap-server kafka-0.kafka-service:9092 --topic test-cluster
```

### 3. 性能测试
```bash
# 生产者性能测试
kubectl exec -it kafka-0 -- kafka-producer-perf-test \
  --topic test-cluster \
  --num-records 100000 \
  --record-size 1024 \
  --throughput 10000 \
  --producer-props bootstrap.servers=kafka-0.kafka-service:9092,kafka-1.kafka-service:9092,kafka-2.kafka-service:9092

# 消费者性能测试
kubectl exec -it kafka-0 -- kafka-consumer-perf-test \
  --topic test-cluster \
  --messages 100000 \
  --bootstrap-server kafka-0.kafka-service:9092,kafka-1.kafka-service:9092,kafka-2.kafka-service:9092
```

## 外部访问配置

### NodePort 服务
```yaml
apiVersion: v1
kind: Service
metadata:
  name: kafka-external
  namespace: default
spec:
  type: NodePort
  ports:
  - port: 9092
    targetPort: 9092
    nodePort: 30092
    name: kafka-0
  - port: 9093
    targetPort: 9093
    nodePort: 30093
    name: kafka-1
  - port: 9094
    targetPort: 9093
    nodePort: 30094
    name: kafka-2
  selector:
    app: kafka
```

### LoadBalancer 服务
```yaml
apiVersion: v1
kind: Service
metadata:
  name: kafka-loadbalancer
  namespace: default
spec:
  type: LoadBalancer
  ports:
  - port: 9092
    targetPort: 9092
  selector:
    app: kafka
```

## 应用程序集成

### Java Spring Boot 配置
```yaml
spring:
  kafka:
    bootstrap-servers: 
      - kafka-0.kafka-service:9092
      - kafka-1.kafka-service:9092
      - kafka-2.kafka-service:9092
    producer:
      key-serializer: org.apache.kafka.common.serialization.StringSerializer
      value-serializer: org.apache.kafka.common.serialization.StringSerializer
      acks: all
      retries: 3
      batch-size: 16384
      linger-ms: 5
    consumer:
      group-id: myapp-cluster-group
      key-deserializer: org.apache.kafka.common.serialization.StringDeserializer
      value-deserializer: org.apache.kafka.common.serialization.StringDeserializer
      auto-offset-reset: earliest
      enable-auto-commit: false
      max-poll-records: 500
```

### Python 客户端配置
```python
from kafka import KafkaProducer, KafkaConsumer

# 集群配置
BOOTSTRAP_SERVERS = [
    'kafka-0.kafka-service:9092',
    'kafka-1.kafka-service:9092', 
    'kafka-2.kafka-service:9092'
]

# 生产者配置
producer = KafkaProducer(
    bootstrap_servers=BOOTSTRAP_SERVERS,
    value_serializer=lambda x: x.encode('utf-8'),
    acks='all',
    retries=3,
    batch_size=16384,
    linger_ms=5
)

# 消费者配置
consumer = KafkaConsumer(
    'test-cluster',
    bootstrap_servers=BOOTSTRAP_SERVERS,
    group_id='python-cluster-group',
    value_deserializer=lambda m: m.decode('utf-8'),
    auto_offset_reset='earliest',
    enable_auto_commit=False
)
```

## 集群管理

### 主题管理
```bash
# 创建主题
kubectl exec -it kafka-0 -- kafka-topics --bootstrap-server kafka-client-service:9092 --create --topic my-topic --partitions 12 --replication-factor 3

# 修改主题分区
kubectl exec -it kafka-0 -- kafka-topics --bootstrap-server kafka-client-service:9092 --alter --topic my-topic --partitions 18

# 删除主题
kubectl exec -it kafka-0 -- kafka-topics --bootstrap-server kafka-client-service:9092 --delete --topic my-topic

# 查看所有主题
kubectl exec -it kafka-0 -- kafka-topics --bootstrap-server kafka-client-service:9092 --list
```

### 消费组管理
```bash
# 查看消费组
kubectl exec -it kafka-0 -- kafka-consumer-groups --bootstrap-server kafka-client-service:9092 --list

# 查看消费组详情
kubectl exec -it kafka-0 -- kafka-consumer-groups --bootstrap-server kafka-client-service:9092 --describe --group my-group

# 重置消费组偏移量
kubectl exec -it kafka-0 -- kafka-consumer-groups --bootstrap-server kafka-client-service:9092 --group my-group --reset-offsets --to-earliest --topic my-topic --execute
```

### 集群信息查看
```bash
# 查看集群元数据
kubectl exec -it kafka-0 -- kafka-broker-api-versions --bootstrap-server kafka-client-service:9092

# 查看配置
kubectl exec -it kafka-0 -- kafka-configs --bootstrap-server kafka-client-service:9092 --entity-type brokers --entity-name 0 --describe
```

## 监控和日志

### Kafka 指标监控
```bash
# JMX 端口暴露
kubectl port-forward kafka-0 9999:9999

# 使用 JConsole 或其他 JMX 工具连接
# 或者部署 Kafka Exporter for Prometheus
```

### 日志分析
```bash
# 查看 Kafka 日志
kubectl logs -f kafka-0

# 查看特定主题日志
kubectl exec -it kafka-0 -- kafka-dump-log --files /var/lib/kafka/data/my-topic-0/00000000000000000000.log --print-data-log
```

## 扩展集群

### 添加 Kafka Broker
```bash
# 扩展 StatefulSet
kubectl patch statefulset kafka -p '{"spec":{"replicas":4}}'

# 更新控制器选民配置（需要重启现有节点以应用新配置）
# 注意：在 KRaft 模式下，扩展集群需要更新控制器仲裁配置
# 建议在计划的维护窗口期间进行扩容操作

# 创建数据再平衡计划
kubectl exec -it kafka-0 -- kafka-reassign-partitions --bootstrap-server kafka-client-service:9092 --topics-to-move-json-file topics.json --broker-list "0,1,2,3" --generate

# 执行再平衡
kubectl exec -it kafka-0 -- kafka-reassign-partitions --bootstrap-server kafka-client-service:9092 --reassignment-json-file reassignment.json --execute
```

## 备份和恢复

### 主题备份
```bash
# 使用 MirrorMaker 进行跨集群复制
kubectl run kafka-mirror-maker --image=confluentinc/cp-kafka:7.4.0 --restart=Never -- \
kafka-mirror-maker --consumer.config source.properties --producer.config target.properties --whitelist ".*"
```

### 配置备份
```bash
# 导出集群配置
kubectl exec -it kafka-0 -- kafka-configs --bootstrap-server kafka-client-service:9092 --entity-type brokers --describe > kafka-config-backup.txt
```

## 故障排除

### 常见问题
1. **Pod 调度失败**: 检查存储类配置，参见上方"存储配置故障排除"章节
2. **控制器选举失败**: 检查网络连接和控制器仲裁配置
3. **Broker 启动失败**: 检查磁盘空间和内存配置
4. **分区不平衡**: 使用重新分配工具平衡负载
5. **消息丢失**: 检查 acks 和副本配置
6. **性能问题**: 调整 JVM 参数和网络配置
7. **存储格式化问题**: 检查 KRaft 存储目录格式化状态

### 日志排查
```bash
# 检查 Kafka 日志
kubectl logs kafka-0

# 检查集群状态
kubectl exec -it kafka-0 -- kafka-log-dirs --bootstrap-server kafka-client-service:9092 --describe

# 检查控制器状态
kubectl exec -it kafka-0 -- kafka-metadata-shell --snapshot /var/lib/kafka/data/__cluster_metadata-0/00000000000000000000.log
```

## 注意事项

1. **资源配置**: 每个节点需要足够的内存和磁盘空间
2. **网络延迟**: 集群节点间网络延迟要低
3. **时间同步**: 确保所有节点时间同步
4. **磁盘性能**: 使用 SSD 以获得更好的性能
5. **JVM 调优**: 根据负载调整 JVM 参数
6. **备份策略**: 定期备份重要主题数据
7. **版本兼容**: 确保客户端和服务端版本兼容
8. **安全配置**: 生产环境建议启用 SASL 认证和 SSL 加密
9. **KRaft 模式**: 此部署使用 KRaft 模式，无需 Zookeeper 依赖
10. **控制器仲裁**: 确保至少有半数以上的控制器节点可用