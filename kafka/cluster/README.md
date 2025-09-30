# Kafka 集群部署

## 概述
此配置部署一个 Kafka 集群，包含 3 个 Zookeeper 节点和 3 个 Kafka Broker，提供高可用性、数据分片和故障转移能力。

## 架构组件
- **Zookeeper 集群**: 3 个节点提供元数据管理和协调服务
- **Kafka 集群**: 3 个 Broker 节点处理消息存储和转发
- **高可用性**: 支持节点故障自动恢复
- **数据复制**: 默认 3 副本确保数据安全

## 部署步骤

1. 应用配置文件：
```bash
kubectl apply -f kafka-cluster.yaml
```

2. 验证 Zookeeper 集群：
```bash
# 检查 Zookeeper 状态
kubectl get pods -l app=zookeeper

# 验证 Zookeeper 集群状态
kubectl exec -it zookeeper-0 -- bash -c "echo stat | nc localhost 2181"
kubectl exec -it zookeeper-1 -- bash -c "echo stat | nc localhost 2181" 
kubectl exec -it zookeeper-2 -- bash -c "echo stat | nc localhost 2181"
```

3. 验证 Kafka 集群：
```bash
# 检查 Kafka 状态
kubectl get pods -l app=kafka

# 查看 Kafka 启动日志
kubectl logs -f kafka-0
```

4. 验证集群功能：
```bash
# 进入 Kafka 容器
kubectl exec -it kafka-0 -- bash

# 创建测试主题
kafka-topics --bootstrap-server kafka-0.kafka-service:9092 --create --topic test-cluster --partitions 6 --replication-factor 3

# 查看主题详情
kafka-topics --bootstrap-server kafka-0.kafka-service:9092 --describe --topic test-cluster
```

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

# 创建数据再平衡计划
kubectl exec -it kafka-0 -- kafka-reassign-partitions --bootstrap-server kafka-client-service:9092 --topics-to-move-json-file topics.json --broker-list "0,1,2,3" --generate

# 执行再平衡
kubectl exec -it kafka-0 -- kafka-reassign-partitions --bootstrap-server kafka-client-service:9092 --reassignment-json-file reassignment.json --execute
```

### 添加 Zookeeper 节点
```bash
# 扩展 Zookeeper（需要更新配置）
kubectl patch statefulset zookeeper -p '{"spec":{"replicas":5}}'

# 更新 Kafka 配置中的 Zookeeper 连接字符串
kubectl patch statefulset kafka -p '{"spec":{"template":{"spec":{"containers":[{"name":"kafka","env":[{"name":"KAFKA_ZOOKEEPER_CONNECT","value":"zookeeper-0.zookeeper-service:2181,zookeeper-1.zookeeper-service:2181,zookeeper-2.zookeeper-service:2181,zookeeper-3.zookeeper-service:2181,zookeeper-4.zookeeper-service:2181"}]}]}}}}'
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
1. **Zookeeper 连接失败**: 检查网络和端口配置
2. **Broker 启动失败**: 检查磁盘空间和内存配置
3. **分区不平衡**: 使用重新分配工具平衡负载
4. **消息丢失**: 检查 acks 和副本配置
5. **性能问题**: 调整 JVM 参数和网络配置

### 日志排查
```bash
# 检查 Zookeeper 日志
kubectl logs zookeeper-0

# 检查 Kafka 日志
kubectl logs kafka-0

# 检查集群状态
kubectl exec -it kafka-0 -- kafka-log-dirs --bootstrap-server kafka-client-service:9092 --describe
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