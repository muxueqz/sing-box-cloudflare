# 阶段 1: 获取 sing-box 二进制
FROM ghcr.io/sagernet/sing-box:latest AS singbox-src

# 阶段 2: 获取 cloudflared 二进制
FROM cloudflare/cloudflared:latest AS cloudflared-src

# 阶段 3: 主镜像（基于 alpine/nginx，自带 nginx 和 gettext 转换工具）
FROM nginx:alpine

# 安装 envsubst (在 gettext 包中) 和 bash/libc6-compat（部分二进制依赖）
RUN apk add --no-cache gettext libc6-compat ca-certificates

# 从前序阶段复制二进制文件
COPY --from=singbox-src /usr/local/bin/sing-box /usr/local/bin/sing-box
COPY --from=cloudflared-src /usr/local/bin/cloudflared /usr/local/bin/cloudflared

# 复制配置模板和启动脚本
COPY nginx.conf.template /etc/nginx/nginx.conf.template
COPY config.json.template /etc/sing-box/config.json.template
COPY config-warp.json.template /etc/sing-box/config-warp.json.template
COPY entrypoint.sh /entrypoint.sh

# 赋予执行权限
RUN chmod +x /entrypoint.sh

# 默认环境变量（可以在运行时覆盖）
ENV UUID=""
ENV TUNNEL_TOKEN=""
# USE_WARP=false 使用 config.json.template（全部直连）；true 使用 config-warp.json.template
ENV USE_WARP="false"
# WARP 账号密钥（warp-reg 或 wgcf 生成，见 README），USE_WARP=true 时必填
ENV WARP_PRIVATE_KEY=""
ENV WARP_RESERVED=""
# 注册时分配的 WARP IPv6（形如 2606:4700:xxx/128），填了会加入隧道本机地址
ENV WARP_IPV6=""
# Reality 443 入站：私钥由 sing-box generate reality-keypair 生成，见 README
ENV REALITY_PRIVATE_KEY=""
ENV REALITY_SERVER_NAME="www.microsoft.com"
ENV REALITY_SHORT_ID=""

ENTRYPOINT ["/entrypoint.sh"]
