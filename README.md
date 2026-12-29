# flyer

把本地 HTML 发布成可分享的网页。默认 1 小时过期，也可以永久；支持密码保护、原地更新、二维码和命令行管理。

服务端是单个 Go 二进制，页面存 SQLite + 本地文件。公网入口由 Caddy 终止 TLS 并反代到 `127.0.0.1:8787`。

## 安装

npm（推荐给 agent；首次运行会下载对应平台的二进制并校验 `checksums.txt`）：

```bash
npx -y @cnife/flyer@latest publish report.html
npm install -g @cnife/flyer
```

Go：

```bash
go install github.com/CNife/flyer/cmd/flyer@latest
```

也可以直接下载 [GitHub Releases](https://github.com/CNife/flyer/releases) 的二进制或压缩包。当前不提供 Homebrew 和 AUR 包。

## 构建

```bash
go build -o dist/flyer ./cmd/flyer
# 或
just build
```

## 开发

需要 Go 1.27+ 与 `just`；跑 lint 还需要 `golangci-lint` 与 `ast-grep`（版本与 CI 一致）。Arch：

```bash
sudo pacman -S just golangci-lint ast-grep
AEL_VERSION=0.3.0 curl -fsSL https://ael.sh | sh   # 安装 AEL 0.3.0 到 ~/.local/bin
```

```bash
just setup                # 挂载 .githooks/pre-commit，每个 clone 一次
just check-fast           # 提交前快检：gofmt / go mod tidy / go vet / actionlint / ast-grep scan
just check-full           # 合入门禁：check-fast + golangci-lint + 全量测试 + npm-test + ast-grep test
just ael-check            # AEL 架构规格检查：ael check --no-daemon --strict
just ast-grep-test        # ast-grep 规则正负自测与 YAML 元规则自检
just vuln                 # 漏洞巡检：govulncheck（独立运行，不计入 check-full）
just npm-test             # npm launcher 测试与打包校验（npm test + npm pack --dry-run）
just test-e2e             # 只跑端到端测试
just docker-smoke flyer:ci # 本地容器 smoke（先 docker build -t flyer:ci .）
just --list               # 全部任务
```

`just test` 包含 `test/e2e`：测试会构建真实二进制，启动只监听 `127.0.0.1` 的临时服务端，覆盖发布、密码、过期、管理、配置和并发。它不连生产地址，也不要求外部服务。CI 是合并前的权威门：PR 上并行运行 `lint`（固定 ast-grep 0.50.0，执行 `just check-fast`、`just ast-grep-test` + golangci-lint）、`test-linux`（`just test-race`）、`test-windows`（`just test`）、`npm`（`just npm-test`）与 `ael`（固定 AEL 0.3.0，执行 `ael check --allow-spec-edit --strict --base` 并附 `ael diff` 摘要）；`vuln` 作为独立 job 运行但不阻断 PR；`test-macos` 与 `release-config` 仅在每周 schedule 与 workflow_dispatch 运行，`release-config` 在 PR 修改打包、容器或版本号相关文件时也会按需运行。

## 服务端部署

```bash
# 系统用户和目录
sudo useradd --system --home /opt/flyer --shell /usr/sbin/nologin flyer
sudo install -d -o flyer -g flyer -m 0750 /opt/flyer

# 二进制：生产部署使用 GitHub Release 资产，不要用本地 dist/flyer
VERSION=0.2.0   # 替换为当前发布版本
curl -fLO "https://github.com/CNife/flyer/releases/download/v${VERSION}/flyer_${VERSION}_linux_amd64"
curl -fLO "https://github.com/CNife/flyer/releases/download/v${VERSION}/checksums.txt"
grep " flyer_${VERSION}_linux_amd64$" checksums.txt | sha256sum -c -
sudo install -o flyer -g flyer -m 0750 "flyer_${VERSION}_linux_amd64" /opt/flyer/flyer

# 生成配置，stdout 会打印 admin key（只显示一次）
sudo -u flyer /opt/flyer/flyer init-server \
  --dir /opt/flyer \
  --base-url https://flyer.cnife.cn

# systemd
sudo install -m 0644 deploy/flyer.service /etc/systemd/system/flyer.service
sudo systemctl daemon-reload
sudo systemctl enable --now flyer
```

Caddy 站点配置：

```caddyfile
flyer.cnife.cn {
    encode zstd gzip
    reverse_proxy 127.0.0.1:8787
}
```

```bash
sudo caddy validate --config /etc/caddy/Caddyfile
sudo systemctl reload caddy
curl https://flyer.cnife.cn/health
```

### Docker

镜像同时提供 `linux/amd64` 和 `linux/arm64`：

```bash
docker run -d --name flyer \
  -p 127.0.0.1:8787:8787 \
  -v flyer-data:/data \
  -e FLYER_BASE_URL=https://flyer.example.com \
  ghcr.io/cnife/flyer:latest

docker logs flyer 2>&1 | head    # 首次启动会打印 admin key
```

或者用仓库里的 `compose.yaml`：

```bash
FLYER_BASE_URL=https://flyer.example.com docker compose up -d
```

容器内监听 `0.0.0.0:8787`，默认只绑宿主机的 `127.0.0.1:8787`；前面仍要放 Caddy/Traefik 做 TLS。`/data` 持久化 `config.toml`、SQLite 和页面文件。首次启动会按 `FLYER_BASE_URL` 生成配置；之后修改域名，请编辑卷里的 `config.toml` 并重启。若用 bind mount 而不是 named volume，宿主机目录需要属于 `10001:10001`。

### 服务端目录

```text
/opt/flyer/
├── flyer          # 二进制
├── config.toml    # 配置（含 admin key 和 cookie secret）
├── flyer.db       # SQLite
└── pages/         # HTML 文件
```

`config.toml` 默认：

```toml
listen = "127.0.0.1:8787"
base_url = "https://flyer.cnife.cn"
admin_key = "fly_..."
session_secret = "..."
default_ttl = "1h"
max_ttl = "720h"
max_upload_bytes = 10485760
rate_limit_per_hour = 60
cleanup_interval = "15m"
grace_period = "24h"
```

## 客户端

```bash
flyer config set server https://flyer.cnife.cn
flyer config set admin-key fly_...      # 只用于管理命令
flyer admin key create --name agent     # stdout 打印新的 publisher key
flyer config set key fly_...            # 发布时使用
```

配置在 `~/.config/flyer/config.json`，权限 0600。

### 发布

```bash
flyer publish report.html
flyer publish report.html --ttl 24h
flyer publish report.html --permanent
flyer publish report.html --password secret
flyer publish report.html --slug weekly-report
cat report.html | flyer publish -
flyer publish report.html --json
```

stdout 只输出 URL，方便管道；元信息和二维码写到 stderr。终端里默认显示二维码，`--no-qr` 关闭，`--qr` 强制显示。

`--slug` 可选：未指定时生成 8 位随机 Base62 slug；指定时使用自定义 slug（3-64 位，首尾为字母或数字，中间允许字母、数字、`-`、`_`，保留大小写）。保留字 `health`、`api`、`admin`（大小写不敏感）不可用；同名活跃 Page 已存在时返回冲突。

`FLYER_SERVER`、`FLYER_KEY`、`FLYER_ADMIN_KEY`、`FLYER_PASSWORD` 可覆盖配置。

### 更新

```bash
flyer update Ab3dE9xZ report.html
flyer update https://flyer.cnife.cn/Ab3dE9xZ report.html --ttl 24h
flyer update "$URL" report.html --permanent
cat report.html | flyer update Ab3dE9xZ -
```

`update` 原地替换页面 HTML，slug 和链接不变；`created_at`、owner、密码保持原值。`--title` 改标题；不传 `--ttl`/`--permanent` 时保留原过期时间，传 `--ttl` 从当前时间重算，传 `--permanent` 改为永久。已过期页面返回 `409`，需要重新发布。

### 管理

```bash
flyer list                       # 列出当前 key 上传的页面
flyer list --limit 50 --offset 50
flyer open <slug>                # 在默认浏览器中打开仍有效的页面
flyer expire <slug>...           # 让页面立即失效
flyer delete <slug>...           # 立即删除页面
flyer admin key create --name agent
flyer admin key list
flyer admin key revoke 3
flyer admin stats
flyer admin cleanup
```

`list` 输出表格，`--json` 输出服务端结构。publisher key 只能看到和操作自己的页面；admin key 可以看到并操作所有页面。`expire` 后页面在 24 小时宽限期内返回 `410 Gone`，之后由后台清理删除；需要立即删除时用 `delete`。

`open` 会先用 HEAD 确认页面仍有效，再用系统默认浏览器打开；已过期或不存在时直接报错，不启动浏览器。密码保护页会打开解锁页。

## HTTP API

发布：

```bash
curl -X POST https://flyer.cnife.cn/api/pages \
  -H "Authorization: Bearer $FLYER_KEY" \
  -H "Content-Type: application/json" \
  -d '{"html":"<h1>hi</h1>","slug":"weekly-report","title":"Hi","ttl_seconds":3600}'
```

响应：

```json
{
  "slug": "weekly-report",
  "url": "https://flyer.cnife.cn/weekly-report",
  "expires_at": "2026-11-03T11:00:00Z",
  "protected": false
}
```

`slug` 可选，规则与 CLI `--slug` 一致；省略时生成 8 位随机 Base62 slug。slug 非法或是保留字返回 `400`；同名活跃 Page 已存在（或宽限期内非 owner/admin 尝试复用）返回 `409`，错误为 `slug already exists`。

页面管理：

```bash
# 列出当前 key 的页面（admin key 列出全部）
curl "https://flyer.cnife.cn/api/pages?limit=100&offset=0" \
  -H "Authorization: Bearer $FLYER_KEY"

# 让页面立即失效
curl -X POST "https://flyer.cnife.cn/api/pages/Ab3dE9xZ/expire" \
  -H "Authorization: Bearer $FLYER_KEY"

# 立即删除
curl -X DELETE "https://flyer.cnife.cn/api/pages/Ab3dE9xZ" \
  -H "Authorization: Bearer $FLYER_KEY"
```

更新（保持链接不变）：

```bash
curl -X PUT https://flyer.cnife.cn/api/pages/Ab3dE9xZ \
  -H "Authorization: Bearer $FLYER_KEY" \
  -H "Content-Type: application/json" \
  -d '{"html":"<h1>v2</h1>","title":"周报","ttl_seconds":86400}'
```

返回 `200`，结构与发布响应相同。`title`、`ttl_seconds`、`permanent` 省略时保留原值；`permanent: true` 清空过期时间；过期页返回 `409`，别人的页或不存在返回 `404`。

`GET /api/pages` 按 `created_at DESC, slug DESC` 排序，`limit` 默认 100、最大 500，`offset` 默认 0。响应包含 `pages`、`total`、`limit`、`offset`；永久页面的 `expires_at` 省略。

管理端点（需要 admin key）：

- `GET /api/admin/stats`
- `POST /api/admin/cleanup`
- `GET /api/admin/keys`
- `POST /api/admin/keys`
- `DELETE /api/admin/keys/{id}`

`PUT /api/pages/{slug}`、`DELETE /api/pages/{slug}` 和 `POST /api/pages/{slug}/expire` 允许页面所有者或 admin 操作；已过期页面再次 expire 或 update 返回 `409`。

## 行为

- 默认 TTL 1 小时，最大 30 天；`permanent` 永不过期。
- 自定义 slug 为 3-64 位，保留大小写，首尾为字母或数字，中间允许字母、数字、`-`、`_`；保留字 `health`、`api`、`admin`（大小写不敏感）。
- 活跃 slug 冲突返回 `409`；修改已有 Page 用 `update`，不支持修改既有 slug。
- 过期 slug 宽限期内（`expires_at` 到 `expires_at + grace_period`）仅原 owner 或 admin 可复用，过宽限期后任意已认证 key 可复用；复用时标题、密码、owner、`created_at`、TTL 全部重置，不继承旧 Page。
- `update` 原地替换 HTML，slug、URL、owner、密码和 `created_at` 不变；不显式改 TTL 时保留原过期时间。
- 单文件上限 10 MiB，每个 key 每小时 60 次 publish/update。
- 密码用 argon2id 哈希；解锁 cookie 1 小时，且不超过页面剩余寿命。
- 过期后 24 小时内返回 `410 Gone`，之后返回 `404`；后台每 15 分钟清理。
- 页面统一带 `X-Robots-Tag: noindex, nofollow, noarchive`，`/robots.txt` 禁止抓取。
- 页面 URL 是根路径 `/<slug>`，不是 `/<slug>.html`。
- 服务端监听 `127.0.0.1`，不要直接暴露到公网。

## 发布（维护者）

完整流程见 [RELEASING.md](RELEASING.md)。核心约束：

- GitHub Release 资产必须先生成；仓库必须保持 public。
- tag 必须与 `npm/package.json` 的版本一致。
- 发布 workflow 会校验全部 Release 资产的 checksum、运行 Linux 二进制，并对刚推送的镜像做容器 smoke；失败时 npm job 不会开始。
- npm 使用 OIDC staged publish，维护者 2FA 批准后公开；不使用 `NPM_TOKEN`。
- 已发布 tag 不移动、不删除；坏版本发补丁版并 `npm deprecate`。

npm 包在 `npm/`，首次运行按平台从 GitHub Releases 下载原始二进制，校验 `checksums.txt` 后缓存。

## License

MIT。见 [LICENSE](LICENSE)。
