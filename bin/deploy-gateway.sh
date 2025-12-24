#!/usr/bin/env bash
set -euo pipefail

# 改进版 deploy-gateway.sh，解决 pilot config 和 DNS 问题

SSH_USER="root"
REMOTE_ROOT="/opt/higress"
LOCAL_REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"

# 需要同步的目录和文件
SOURCES=(
  "$LOCAL_REPO_ROOT/compose/volumes/pilot/cacerts:compose/volumes/gateway/certs"
  "$LOCAL_REPO_ROOT/compose/volumes/pilot/config:compose/volumes/pilot/config"
)

GATEWAYS=()
PILOT_IP=""
APISERVER_IP=""
SSH_KEY=""

# 解析参数
while [[ $# -gt 0 ]]; do
  case "$1" in
    --gateways) shift; GATEWAYS=($1); shift ;;
    --remote-path) REMOTE_ROOT="$2"; shift 2 ;;
    --ssh-user) SSH_USER="$2"; shift 2 ;;
    --pilot-ip) PILOT_IP="$2"; shift 2 ;;
    --apiserver-ip) APISERVER_IP="$2"; shift 2 ;;
    --ssh-key) SSH_KEY="$2"; shift 2 ;;
    *) echo "Unknown arg $1"; exit 1 ;;
  esac
done

if [ ${#GATEWAYS[@]} -eq 0 ]; then
  echo "Usage: $0 --gateways \"gw1 gw2 gw3\" --pilot-ip <ip> --apiserver-ip <ip>"
  exit 1
fi

if [ -z "$PILOT_IP" ] || [ -z "$APISERVER_IP" ]; then
  echo "Error: --pilot-ip and --apiserver-ip are required"
  exit 1
fi

echo "Deploying gateways: ${GATEWAYS[*]}"
echo "Pilot IP: $PILOT_IP, ApiServer IP: $APISERVER_IP"

# SSH 选项
SSH_OPTS="-o StrictHostKeyChecking=no"
if [ -n "$SSH_KEY" ]; then
  SSH_OPTS="$SSH_OPTS -i $SSH_KEY"
fi

for host in "${GATEWAYS[@]}"; do
  echo "--- Deploying to $host ---"
  
  # 创建远端目录
  ssh $SSH_OPTS "${SSH_USER}@${host}" "mkdir -p ${REMOTE_ROOT}/compose/volumes/{gateway/certs,pilot/config,gateway/log} ${REMOTE_ROOT}/compose/env" || true

  # 同步 cert 和 config
  for src_dst in "${SOURCES[@]}"; do
    src="${src_dst%%:*}"
    dst="${src_dst##*:}"
    if [ -d "$src" ]; then
      echo "  Syncing $src -> $dst"
      rsync -avz --delete $SSH_OPTS "$src/" "${SSH_USER}@${host}:${REMOTE_ROOT}/compose/${dst}/"
    else
      echo "  Warning: $src not found"
    fi
  done

  # 复制 compose 文件和环境文件
  scp $SSH_OPTS -q "$LOCAL_REPO_ROOT/compose/docker-compose.gateway.yml" \
    "${SSH_USER}@${host}:${REMOTE_ROOT}/compose/docker-compose.yml"
  
  if [ -f "$LOCAL_REPO_ROOT/compose/env/gateway.env" ]; then
    scp $SSH_OPTS -q "$LOCAL_REPO_ROOT/compose/env/gateway.env" \
      "${SSH_USER}@${host}:${REMOTE_ROOT}/compose/env/gateway.env"
  fi

  # 生成包含 DNS 映射的 docker-compose override 文件（可选）
  cat > /tmp/docker-compose.override.yml <<EOF
services:
  gateway:
    extra_hosts:
      - "pilot.svc:${PILOT_IP}"
      - "apiserver.svc:${APISERVER_IP}"
      - "console.svc:${APISERVER_IP}"
      - "controller.svc:${APISERVER_IP}"
EOF
  
  scp $SSH_OPTS -q /tmp/docker-compose.override.yml \
    "${SSH_USER}@${host}:${REMOTE_ROOT}/compose/docker-compose.override.yml"
  
  # 启动 gateway（使用 override 文件）
  ssh $SSH_OPTS "${SSH_USER}@${host}" \
    "cd ${REMOTE_ROOT}/compose && docker-compose -f docker-compose.yml -f docker-compose.override.yml pull gateway && docker-compose -f docker-compose.yml -f docker-compose.override.yml up -d gateway"
  
  echo "  Gateway deployed on $host"
done

echo "Deploy complete."