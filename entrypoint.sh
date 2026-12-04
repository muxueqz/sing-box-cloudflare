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

# USE_WARP=false（默认）使用 config.json.template（全部直连）；
# USE_WARP=true 使用 config-warp.json.template（IPv4 走 WARP，按入站分流）
USE_WARP="${USE_WARP:-false}"
case "$USE_WARP" in
  true|1|yes|True|TRUE|Yes)
    if [ -z "$WARP_PRIVATE_KEY" ]; then
      echo "Error: WARP_PRIVATE_KEY is required when USE_WARP=true. Generate with warp-reg (https://github.com/badafans/warp-reg) or wgcf."
      exit 1
    fi

    if [ -z "$WARP_RESERVED" ]; then
      echo "Warning: WARP_RESERVED not set, falling back to [0,0,0]. Connection may be unstable; get the real value with warp-reg or wgcf."
      WARP_RESERVED='[0,0,0]'
    fi

    # WARP 隧道本机地址：WARP_IPV6 设置时为双栈（IPv4 + 账号分配的 WARP IPv6）
    if [ -n "${WARP_IPV6:-}" ]; then
        WARP_LOCAL_ADDRESS="[\"172.16.0.2/32\",\"$WARP_IPV6\"]"
    else
        WARP_LOCAL_ADDRESS='["172.16.0.2/32"]'
    fi
    # envsubst 只读环境变量，必须 export
    export WARP_PRIVATE_KEY WARP_RESERVED WARP_LOCAL_ADDRESS
    CONFIG_TEMPLATE=/etc/sing-box/config-warp.json.template
    ;;
  *)
    USE_WARP=false
    CONFIG_TEMPLATE=/etc/sing-box/config.json.template
    ;;
esac

echo "--- Generating configurations (USE_WARP=$USE_WARP) ---"
# 替换环境变量并生成最终配置文件
envsubst '$UUID' < /etc/nginx/nginx.conf.template > /etc/nginx/nginx.conf
envsubst '$UUID $WARP_PRIVATE_KEY $WARP_RESERVED $WARP_LOCAL_ADDRESS' < "$CONFIG_TEMPLATE" > /etc/sing-box/config.json

# 渲染结果快速校验：环境变量缺失/非法时立即失败，给出可定位的错误
if ! sing-box check -c /etc/sing-box/config.json; then
  echo "Error: rendered /etc/sing-box/config.json failed 'sing-box check'. Check env vars: UUID, WARP_PRIVATE_KEY, WARP_RESERVED, WARP_IPV6."
  exit 1
fi

echo "--- Starting sing-box ---"
sing-box run -c /etc/sing-box/config.json &

echo "--- Starting nginx ---"
nginx &

echo "--- Starting cloudflared tunnel ---"
# cloudflared 会在后台运行，并保持前台以便让容器不退出
exec cloudflared tunnel --no-autoupdate run --token "$TUNNEL_TOKEN"
