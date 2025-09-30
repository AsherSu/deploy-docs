# Kafka 单节点部署

## 概述
此配置部署一个单节点的 Kafka 服务，包含 Zookeeper 和 Kafka Broker，适用于开发环境或小规模应用。

## 架构组件
- **Zookeeper**: 集群协调服务，管理 Kafka 元数据
- **Kafka Broker**: 消息代理服务，处理消息的存储和转发

## 部署步骤

1. 应用配置文件：
```bash
kubectl apply -f kafka-deployment.yaml
```

2. 验证部署：
```bash
# 检查 Pod 状态
kubectl get pods -l app=zookeeper
kubectl get pods -l app=kafka

# 检查服务状态
kubectl get svc zookeeper-service kafka-service
```

3. 等待服务完全启动：
```bash
# 查看启动日志
kubectl logs -f $(kubectl get pod -l app=zookeeper -o jsonpath='{.items[0].metadata.name}')
kubectl logs -f $(kubectl get pod -l app=kafka -o jsonpath='{.items[0].metadata.name}')
```

## 测试 Kafka

### 1. 进入 Kafka 容器
```bash
kubectl exec -it $(kubectl get pod -l app=kafka -o jsonpath='{.items[0].metadata.name}') -- bash
```

### 2. 创建主题
```bash
kafka-topics --bootstrap-server localhost:9092 --create --topic test-topic --partitions 3 --replication-factor 1
```

### 3. 查看主题列表
```bash
kafka-topics --bootstrap-server localhost:9092 --list
```

### 4. 查看主题详情
```bash
kafka-topics --bootstrap-server localhost:9092 --describe --topic test-topic
```

### 5. 生产消息
```bash
# 启动生产者
kafka-console-producer --bootstrap-server localhost:9092 --topic test-topic
# 输入消息，每行一条，Ctrl+C 退出
```

### 6. 消费消息
```bash
# 启动消费者（在另一个终端）
kubectl exec -it $(kubectl get pod -l app=kafka -o jsonpath='{.items[0].metadata.name}') -- \
kafka-console-consumer --bootstrap-server localhost:9092 --topic test-topic --from-beginning
```

## 外部访问配置

### NodePort 服务
```yaml
apiVersion: v1
kind: Service
metadata:
  name: kafka-external-service
  namespace: default
spec:
  type: NodePort
  ports:
  - port: 9092
    targetPort: 9092
    nodePort: 30092
  selector:
    app: kafka
```

### 客户端连接配置
```properties
# 集群内访问
bootstrap.servers=kafka-service:9092

# 集群外访问（通过 NodePort）
bootstrap.servers=<node-ip>:30092
```

## 应用程序集成示例

### Java Spring Boot
```yaml
# application.yml
spring:
  kafka:
    bootstrap-servers: kafka-service:9092
    producer:
      key-serializer: org.apache.kafka.common.serialization.StringSerializer
      value-serializer: org.apache.kafka.common.serialization.StringSerializer
    consumer:
      group-id: myapp-group
      key-deserializer: org.apache.kafka.common.serialization.StringDeserializer
      value-deserializer: org.apache.kafka.common.serialization.StringDeserializer
      auto-offset-reset: earliest
```

### Python 客户端
```python
from kafka import KafkaProducer, KafkaConsumer

# 生产者
producer = KafkaProducer(
    bootstrap_servers=['kafka-service:9092'],
    value_serializer=lambda x: x.encode('utf-8')
)

# 发送消息
producer.send('test-topic', 'Hello Kafka!')

# 消费者
consumer = KafkaConsumer(
    'test-topic',
    bootstrap_servers=['kafka-service:9092'],
    group_id='my-group',
    value_deserializer=lambda m: m.decode('utf-8')
)

for message in consumer:
    print(f"Received: {message.value}")
```

## 配置说明

### Kafka 配置
- **Broker ID**: 1
- **副本因子**: 1（单节点）
- **分区数**: 3（默认）
- **日志保留**: 7 天
- **日志大小**: 1GB

### Zookeeper 配置
- **客户端端口**: 2181
- **会话超时**: 配置为适合单节点使用
- **自动清理**: 启用快照清理

### 存储配置
- **Kafka 数据**: 10Gi PVC
- **Zookeeper 数据**: 2Gi PVC
- **Zookeeper 日志**: 1Gi PVC

## 监控和管理

### 查看 Kafka 状态
```bash
# 检查集群状态
kafka-broker-api-versions --bootstrap-server localhost:9092

# 查看消费组
kafka-consumer-groups --bootstrap-server localhost:9092 --list

# 查看消费组详情
kafka-consumer-groups --bootstrap-server localhost:9092 --describe --group <group-id>
```

### 性能测试
```bash
# 生产者性能测试
kafka-producer-perf-test --topic test-topic --num-records 10000 --record-size 1024 --throughput 1000 --producer-props bootstrap.servers=localhost:9092

# 消费者性能测试
kafka-consumer-perf-test --topic test-topic --messages 10000 --bootstrap-server localhost:9092
```

## 常见问题

### 1. Kafka 启动失败
检查 Zookeeper 是否先启动：
```bash
kubectl logs $(kubectl get pod -l app=kafka -o jsonpath='{.items[0].metadata.name}')
```

### 2. 无法连接到 Kafka
检查网络配置和监听地址设置。

### 3. 消息丢失
检查副本因子和 acks 配置。

## 注意事项

1. 单节点部署没有高可用性保障
2. 副本因子设置为 1，适合开发测试环境
3. 生产环境建议使用集群部署
4. 监控磁盘空间，定期清理旧日志
5. 根据实际负载调整 JVM 堆内存大小
6. 考虑网络分区和故障处理策略