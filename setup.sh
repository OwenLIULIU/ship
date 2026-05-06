#!/bin/bash
set -e

echo "🚀 [Setup] 开始初始化数字办公室基础设施..."

# 1. 检查并克隆 Multica 仓库
if [ ! -d "multica" ]; then
    echo "📦 [Setup] 正在下载 Multica 开源核心..."
    git clone https://github.com/multica-ai/multica.git
else
    echo "✅ [Setup] Multica 仓库已存在，跳过克隆。"
fi

# 2. 检查环境变量文件
if [ ! -f ".env" ]; then
    echo "⚠️  [Setup] 找不到 .env 文件。请复制 .env.example 并填写必要信息(如 API KEY)。"
    exit 1
fi

# 3. 赋予 Postgres 初始化脚本执行权限
chmod +x postgres-init/init-dbs.sh

echo "🎉 [Setup] 初始化完成！"
echo "👉 请确保你已经在 .env 中填写了 API Key。"
echo "👉 运行 'docker compose up -d' 启动你的系统！"
