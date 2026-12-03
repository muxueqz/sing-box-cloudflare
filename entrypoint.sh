#!/bin/sh

# 检查必要变量
if [ -z "$UUID" ]; then
  echo "Error: UUID environment variable is required."
  exit 1
fi

if [ -z "$TUNNEL_TOKEN" ]; then
  echo "Error: TUNNEL_TOKEN environment variable is required for cloudflared."
  exit 1
fi

if [ -z "$WARP_PRIVATE_KEY" ]; then
  echo "Error: WARP_PRIVATE_KEY is required. Generate with warp-reg (https://github.com/badafans/warp-reg) or wgcf."
  exit 1
fi

if [ -z "$WARP_RESERVED" ]; then
  echo "Error: WARP_RESERVED is required, e.g. WARP_RESERVED=[123,45,78] (from warp-reg output)."
  exit 1
fi

echo "--- Generating configurations ---"
# WARP endpoint 与本机地址：默认域名（A/AAAA 双栈），IPv6-only 机器可覆盖为 IPv6 地址
WARP_SERVER="${WARP_SERVER:-engage.cloudflareclient.com}"
if [ -n "${WARP_IPV6:-}" ]; then
    WARP_LOCAL_ADDRESS="[\"172.16.0.2/32\",\"$WARP_IPV6\"]"
else
    WARP_LOCAL_ADDRESS='["172.16.0.2/32"]'
fi
# 替换环境变量并生成最终配置文件
envsubst '$UUID' < /etc/nginx/nginx.conf.template > /etc/nginx/nginx.conf
envsubst '$UUID $WARP_PRIVATE_KEY $WARP_RESERVED $WARP_SERVER $WARP_LOCAL_ADDRESS' < /etc/sing-box/config.json.template > /etc/sing-box/config.json

echo "--- Starting sing-box ---"
sing-box run -c /etc/sing-box/config.json &

echo "--- Starting nginx ---"
nginx &

echo "--- Starting cloudflared tunnel ---"
# cloudflared 会在后台运行，并保持前台以便让容器不退出
exec cloudflared tunnel --no-autoupdate run --token "$TUNNEL_TOKEN"
