# flyer 开发任务入口。pre-commit 与 CI 调用的都是这里的 recipe。
set shell := ["bash", "-euo", "pipefail", "-c"]

version := `git describe --tags --always --dirty 2>/dev/null || echo dev`
ldflags := "-s -w -X github.com/CNife/flyer/internal/cli.Version=" + version

# 列出所有任务
default:
    @just --list

# 一次性：把 .githooks 挂到 git
setup:
    git config core.hooksPath .githooks
    chmod +x .githooks/pre-commit
    @echo "pre-commit 已启用；需要跳过时用 git commit --no-verify"

# 构建 dist/flyer
build:
    mkdir -p dist
    CGO_ENABLED=0 go build -trimpath -ldflags "{{ ldflags }}" -o dist/flyer ./cmd/flyer

# 就地格式化
fmt:
    gofmt -l -w .

# 校验格式，不改文件
fmt-check:
    @out="$(gofmt -l .)"; if [ -n "$out" ]; then echo "$out"; echo "格式不符合 gofmt，运行 just fmt" >&2; exit 1; fi

# 校验 go.mod/go.sum 已 tidy
tidy-check:
    go mod tidy -diff

# go vet
vet:
    go vet ./...

# 全部测试（随机顺序；test/e2e 会用真实二进制启动本地服务端）
test:
    go test -shuffle=on ./...

# 只跑端到端测试
test-e2e:
    go test -shuffle=on ./test/e2e

# 竞态检测
test-race:
    go test -race -shuffle=on ./...

# 全量测试：Linux 跑 race，其他平台跑普通测试
test-all:
    if [ "$(uname -s)" = Linux ]; then just test-race; else just test; fi

# 需要本机装 golangci-lint，版本与 .github/workflows/ci.yml 保持一致
lint:
    golangci-lint run

# 漏洞扫描（版本锁在 go.mod 的 tool 指令里）
vuln:
    go tool govulncheck ./...

# 校验 workflow 语法
workflows:
    go tool actionlint

# AEL 架构规格检查
ael-check:
    ael check --no-daemon --strict

# ast-grep 单文件结构边界扫描
ast-grep-scan:
    ast-grep scan

# ast-grep 规则正负自测与 YAML 元规则自检
ast-grep-test:
    ast-grep test --skip-snapshot-tests
    ast-grep scan .ast-grep/rules

# 提交前快检：仅静态检查，秒级
check-fast: fmt-check tidy-check vet workflows ast-grep-scan

# npm launcher 测试与打包校验
npm-test:
    cd npm && npm test && npm pack --dry-run

# 容器 smoke（默认 flyer:ci；CONTAINER_ENGINE=podman 可换引擎）
docker-smoke image="flyer:ci":
    bash scripts/docker-smoke.sh "{{image}}"

# 校验已发布 GitHub Release 的资产与 Linux 二进制（需要 gh）
release-verify tag:
    bash scripts/verify-release.sh "{{tag}}"

# 合入门禁：静态检查 + lint + 全量测试（含 E2E）+ npm 包校验
check-full: check-fast lint test-all npm-test ast-grep-test
