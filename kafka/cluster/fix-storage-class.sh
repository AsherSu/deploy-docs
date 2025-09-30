#!/bin/bash

# Kafka 集群存储类问题修复脚本
# 此脚本帮助诊断和修复 PVC 调度失败问题

set -e

echo "=== Kafka 存储类问题诊断脚本 ==="
echo

# 检查 kubectl 是否可用
if ! command -v kubectl &> /dev/null; then
    echo "错误: kubectl 命令未找到，请先安装 kubectl"
    exit 1
fi

# 检查集群连接
echo "1. 检查 Kubernetes 集群连接..."
if ! kubectl cluster-info &> /dev/null; then
    echo "错误: 无法连接到 Kubernetes 集群"
    echo "请检查 kubeconfig 配置或集群状态"
    exit 1
fi
echo "✓ 集群连接正常"
echo

# 检查存储类
echo "2. 检查可用的存储类..."
storageClasses=$(kubectl get storageclass --no-headers 2>/dev/null || true)
if [ -z "$storageClasses" ]; then
    echo "⚠️  未找到任何存储类"
    echo
    echo "解决方案："
    echo "1. 联系集群管理员配置存储类"
    echo "2. 或使用本地存储（仅限开发环境）："
    echo "   kubectl apply -f kafka-cluster-examples.yaml  # 应用本地存储类示例"
    exit 1
fi

echo "发现以下存储类："
kubectl get storageclass
echo

# 检查默认存储类
defaultStorageClass=$(kubectl get storageclass -o jsonpath='{.items[?(@.metadata.annotations.storageclass\.kubernetes\.io/is-default-class=="true")].metadata.name}' 2>/dev/null || true)

if [ -n "$defaultStorageClass" ]; then
    echo "✓ 发现默认存储类: $defaultStorageClass"
    echo
    echo "建议操作："
    echo "1. 编辑 kafka-cluster.yaml"
    echo "2. 删除或注释掉 'storageClassName: standard' 行"
    echo "3. 让 Kubernetes 自动使用默认存储类"
    echo
    read -p "是否自动修复 kafka-cluster.yaml? (y/n): " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        if [ -f kafka-cluster.yaml ]; then
            cp kafka-cluster.yaml kafka-cluster.yaml.backup
            sed -i 's/storageClassName: standard/# storageClassName: standard  # 使用默认存储类/g' kafka-cluster.yaml
            echo "✓ 已修复 kafka-cluster.yaml (备份保存为 kafka-cluster.yaml.backup)"
            echo "现在可以运行: kubectl apply -f kafka-cluster.yaml"
        else
            echo "错误: 未找到 kafka-cluster.yaml 文件"
        fi
    fi
else
    echo "⚠️  未发现默认存储类"
    echo
    echo "可用选项："
    while IFS= read -r line; do
        storageClassName=$(echo "$line" | awk '{print $1}')
        echo "- $storageClassName"
    done <<< "$storageClasses"
    echo
    echo "建议操作："
    echo "1. 选择一个存储类名称"
    echo "2. 编辑 kafka-cluster.yaml"
    echo "3. 将 'storageClassName: standard' 改为 'storageClassName: <chosen-storage-class>'"
    echo
    echo "或者设置默认存储类："
    echo "kubectl patch storageclass <storage-class-name> -p '{\"metadata\": {\"annotations\":{\"storageclass.kubernetes.io/is-default-class\":\"true\"}}}'"
fi

echo
echo "3. 检查现有的 Kafka PVC 状态..."
kafkaPVCs=$(kubectl get pvc | grep kafka-data || true)
if [ -n "$kafkaPVCs" ]; then
    echo "发现以下 Kafka PVC："
    kubectl get pvc | grep kafka-data
    echo
    pendingPVCs=$(kubectl get pvc | grep kafka-data | grep Pending || true)
    if [ -n "$pendingPVCs" ]; then
        echo "⚠️  发现 Pending 状态的 PVC，这是问题的根源"
        echo "修复存储类配置后，可能需要删除现有的 PVC："
        echo "kubectl delete pvc -l app=kafka"
        echo "然后重新部署 Kafka 集群"
    else
        echo "✓ 所有 PVC 状态正常"
    fi
else
    echo "未发现 Kafka PVC，这是首次部署"
fi

echo
echo "=== 诊断完成 ==="
echo
echo "更多帮助请参考："
echo "- README.md 中的存储配置故障排除章节"
echo "- kafka-cluster-examples.yaml 中的配置示例"