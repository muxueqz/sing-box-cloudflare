#!/bin/bash
# podman 部署脚本：自动安装 podman/crun，拉取 GHCR 镜像并启动容器
#
# 用法：
#   ./deploy-docker-img.sh              # install → pull → start 一条龙
#   ./deploy-docker-img.sh [install|pull|start|stop|logs]
#
# 凭据：仓库根目录 .env 需包含以下变量：
#   UUID=your-uuid
#   TUNNEL_TOKEN=your-cloudflare-tunnel-token
# 可选：USE_WARP=true 启用 WARP 出站（默认 false，全部直连），启用时还需：
#   WARP_PRIVATE_KEY=your-warp-private-key
#   WARP_RESERVED=[123,45,78]     # 可选，默认 [0,0,0]，推荐设置
# 可选（IPv6-only 机器）：
#   WARP_IPV6=2606:4700:xxx/128   # warp-reg 输出的 IPv6 字段，加入隧道本机地址
# Reality 443 入站（必填私钥，见 README 的生成方法）：
#   REALITY_PRIVATE_KEY=your-reality-private-key
#   REALITY_SERVER_NAME=www.microsoft.com   # 可选，默认 www.microsoft.com
#   REALITY_SHORT_ID=0123abcd               # 可选，建议 8 位 hex
# WARP 密钥获取（一次性，任选其一）：
#   warp-reg: https://github.com/badafans/warp-reg
#   wgcf:     wgcf register --accept-tos && wgcf generate

set -euo pipefail

#IMAGE="${IMAGE:-ghcr.io/muxueqz/sing-box-cloudflare:latest}"
IMAGE="${IMAGE:-gh-proxy.org/docker/ghcr.io/muxueqz/sing-box-cloudflare:latest}"
CONTAINER_NAME=sing-box-cloudflare
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

log() { echo "[deploy-docker-img] $*"; }

# 安装 podman/crun：Debian/Ubuntu 走 apt，Alpine 走 apk，RHEL 系走 dnf
install_deps() {
    if command -v podman >/dev/null 2>&1 && command -v crun >/dev/null 2>&1; then
        log "podman/crun 已安装，跳过"
        return
    fi
    if command -v apt-get >/dev/null 2>&1; then
        apt-get update
        apt-get install -y --no-install-recommends podman crun uidmap dbus-user-session
    elif command -v apk >/dev/null 2>&1; then
        apk add --no-cache podman crun
    elif command -v dnf >/dev/null 2>&1; then
        dnf install -y podman crun
    else
        echo "未识别的包管理器，请手动安装 podman 和 crun" >&2
        exit 1
    fi
    log "podman $(podman --version | awk '{print $3}') / crun 已就绪"
}

pull() {
    # 私有镜像时需先：podman login ghcr.io
    podman pull "$IMAGE" || {
        echo "拉取失败：若为私有镜像请先 podman login ghcr.io 后重试" >&2
        exit 1
    }
}

start() {
    [ -f "$SCRIPT_DIR/.env" ] || { echo "缺少 $SCRIPT_DIR/.env（需含 UUID 和 TUNNEL_TOKEN）" >&2; exit 1; }
    # 旧容器存在则先移除
    podman rm -f "$CONTAINER_NAME" 2>/dev/null || true
    podman run -d \
        --name "$CONTAINER_NAME" \
        --restart unless-stopped \
        --network host \
        --env-file "$SCRIPT_DIR/.env" \
        "$IMAGE"
    log "已启动，查看日志: podman logs -f $CONTAINER_NAME"
}

case "${1:-all}" in
    all)     install_deps; pull; start ;;
    install) install_deps ;;
    pull)    pull ;;
    start)   start ;;
    stop)    podman rm -f "$CONTAINER_NAME" ;;
    logs)    podman logs -f "$CONTAINER_NAME" ;;
    *)       echo "用法: $0 [all|install|pull|start|stop|logs]"; exit 1 ;;
esac
