# flyer

把 HTML 发布为按 slug 寻址、可过期、可加密码保护的 Page，并用 API key 控制发布与管理的 Go 服务与 CLI。

## 工作区

- `justfile` 是本地与 CI 共用的任务入口；每个 clone 跑一次 `just setup` 挂载 `.githooks/pre-commit`。
- 提交前门禁跑 `just check-fast`（gofmt / go mod tidy / go vet / actionlint / ast-grep scan，秒级）；合入前跑 `just check-full`（快检 + golangci-lint / 全量测试 / npm 包校验 / ast-grep test）；`just ael-check` 为 AEL 架构规格检查；`just vuln` 为独立漏洞巡检。
- 交付走功能分支 + PR，PR 合并由维护者完成。
- 版本号在 `npm/package.json`（SemVer），tag 必须与版本一致；发版、修改发布配置或仓库可见性前，先读并遵守 [RELEASING.md](RELEASING.md)。agent 不 push tag、不发布 npm、不代做 2FA 批准。

## 测试策略

- 默认写端到端测试：构建真实二进制，启动只监听 `127.0.0.1` 的临时服务端，从 CLI/HTTP 边界验证用户可见行为。
- 单元测试只补 E2E 无法稳定制造的缺口：注入时钟、确定随机数、内部错误分支、并发边界。不要回填测试替身来复述生产代码的组装逻辑。
- `just test` 包含 `test/e2e`；新增测试优先复用 `test/e2e/harness_test.go`，不要另建测试入口。
- CI 是权威门；本地通过不能成为跳过 CI 测试的理由。

## 领域模型

- 本仓库是单上下文，业务术语以根目录 `GLOSSARY.md` 为准。
- 探索代码库或讨论业务概念前先读 `GLOSSARY.md`；输出命名与代码命名使用词表术语，避免使用词表列出的同义词。
- 出现新术语或术语冲突时按 `domain-modeling` 当场确认，并更新 `GLOSSARY.md`。
- 架构决策与组件边界以 `.ael/` 为准；改代码前跑 `ael contract <file>`，改完代码后跑 `just ael-check`，改 `.ael/` 后跑 `ael pin` 并在 review 时接受规格变更。
- 架构与结构边界规则位于 `.ast-grep/rules/`（测试在 `.ast-grep/rule-tests/`），通过 `ast-grep scan` 与 `ast-grep test` 校验；`refactor`、`fix` 或评审中发现可机械判定的边界问题时在同一变更补规则与测试，合理例外集中在规则 YAML 的 `ignores:` 并写明 `# Reason:`。

## 按需参考

- Issue 用 GitHub issues（`CNife/flyer`，`gh` CLI）管理。
