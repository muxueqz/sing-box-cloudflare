# sing-box-cloudflare

sing-box + nginx + cloudflared tunnel 容器镜像。

## 构建镜像（GitHub Actions）

推送到 `main` 分支（或手动 `workflow_dispatch`）会触发 `.github/workflows/build.yml`：

- 使用 **podman build** 构建镜像
- 推送到 `ghcr.io/<owner>/<repo>`，标签：`latest` 和 `commit sha`

首次使用前需在仓库 Settings → Actions → General 中给 `GITHUB_TOKEN` 勾选
Read and write permissions（workflow 已声明 `packages: write`）。
推出来的 GHCR 包默认是 private，要么改为 public，要么部署机 `podman login ghcr.io`。

## 部署（目标机器）

```bash
# 准备 .env（与脚本同目录）：
#   UUID=your-uuid
#   TUNNEL_TOKEN=your-cloudflare-tunnel-token
#   WARP_PRIVATE_KEY=your-warp-private-key
#   WARP_RESERVED=[123,45,78]
sudo ./deploy-docker-img.sh           # install → pull → start 一条龙
sudo ./deploy-docker-img.sh logs      # 跟踪日志
sudo ./deploy-docker-img.sh stop      # 停止并移除容器
```

`install` 子命令按发行版自动安装 podman/crun（apt/apk/dnf）。
镜像地址可用环境变量 `IMAGE` 覆盖，默认 `ghcr.io/你的用户名/sing-box-cloudflare:latest`——
把它改成实际仓库地址后提交。

## WARP 密钥

`USE_WARP` 默认为 `false`：全部流量直连（使用 `config.json.template`）。
在 `.env` 里设置 `USE_WARP=true` 后启用 WARP（使用 `config-warp.json.template`）：
IPv4 流量经 sing-box wireguard 出站走 Cloudflare WARP，Google 域名与 IPv6 直连；
`WARP_PRIVATE_KEY`、`WARP_RESERVED` 此时必填。一次性获取方式（任选其一，需有 IPv4 网络）：

```bash
# 方式一：warp-reg（单二进制）
curl -sLo warp-reg https://github.com/badafans/warp-reg/releases/download/v1.0/main-linux-amd64
chmod +x warp-reg && ./warp-reg

# 方式二：wgcf
wgcf register --accept-tos && wgcf generate
```

取输出的 `private_key` 填入 `WARP_PRIVATE_KEY`，`reserved` 数组填入
`WARP_RESERVED`（如 `[123,45,78]`）。密钥长期复用，无需重复生成。
`WARP_RESERVED` 可选（缺省 `[0,0,0]`），推荐设置以保证连接稳定。

WARP endpoint 默认为域名 `engage.cloudflareclient.com`（A/AAAA 双栈）。
可选设置 `WARP_IPV6=2606:4700:xxx/128`（warp-reg 输出的 IPv6 字段），
将账号分配的 WARP IPv6 加入隧道本机地址，形成双栈隧道。

## Reality 443 入站

容器同时监听 **TCP 443**（VLESS + Reality + XTLS-Vision），与 WS 路径相互独立：

- 密钥生成（一次性，任意有 sing-box 的机器）：

```bash
sing-box generate reality-keypair
# 输出 PrivateKey / PublicKey：
#   PrivateKey → .env 的 REALITY_PRIVATE_KEY（服务端）
#   PublicKey  → 客户端配置的 publicKey
```

- `REALITY_SERVER_NAME` 默认 `www.microsoft.com`（要求目标站支持 TLSv1.3 + H2、非跳转域名）
- `REALITY_SHORT_ID` 可选（建议 8 位 hex，如 `0123abcd`），用于抗指纹随机化

## mihomo / Clash.Meta 客户端配置

```yaml
proxies:
  - name: sing-box-reality
    type: vless
    server: <服务器IPv6地址>
    port: 443
    uuid: <与 .env 相同的 UUID>
    network: tcp
    tls: true
    udp: true
    flow: xtls-rprx-vision
    servername: www.microsoft.com
    reality-opts:
      public-key: <reality-keypair 输出的 PublicKey>
      short-id: "<与 .env 相同的 REALITY_SHORT_ID>"
    client-fingerprint: chrome
```

## 三条 WS 路径

| 路径 | Google 域名 | 其他 IPv4 | IPv6 |
|------|------------|-----------|------|
| `/ws/$UUID` | 走 WARP | 走 WARP | 直连 |
| `/ws-no-google-warp/$UUID` | 直连 | 走 WARP | 直连 |
| `/ws-no-warp/$UUID` | 直连 | 直连 | 直连 |

IPv4 流量经 sing-box wireguard 出站走 Cloudflare WARP。

