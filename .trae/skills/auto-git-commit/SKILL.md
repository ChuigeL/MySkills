---
name: auto-git-commit
description: 每次完成一处实际改动后自动执行 git 提交，提交信息概括改动内容，并通过仓库现有 SSH remote 推送。Use when the user asks for auto commit, commit and push after each change, or 每次改动自动提交。
---

# 改动后自动提交并推送

> 基于 github/awesome-copilot 的 git-commit（MIT）、LobeHub auto-commit 技能和 Claude Code 的提交实践改写。来源见 `SOURCE.md`。

## 何时使用

适用：

- 用户说“每次改动自动提交”“改完就 commit”“自动 git”“提交并推送”
- 项目规则或 `AGENTS.md` 已约定每次改动自动提交
- 用户在一次任务中要求持续提交，不想每步手动确认

不适用：

- 用户只要 commit message，不执行提交
- 正在 merge、rebase、cherry-pick、revert，或存在未解决的冲突
- 只读分析、问答，没有文件改动
- 用户要求 amend、rebase、reset --hard、force push 或修改历史

用户没有要求自动提交时，不要因为加载了本技能就每次改动都提交；按普通流程处理。

## 提交节奏

- 每完成一个“可以独立描述”的改动提交一次：修好一个 bug、加完一个功能、更新一组相关文档或配置。
- 不要每保存一个文件就提交；也不要把互不相关的改动塞进同一个 commit。
- 一次任务有多个独立改动时，拆成多个 commit，每个 commit 都能单独回滚。
- 改完先做最小验证：相关测试、lint、类型检查或手动运行。验证失败时先修复，不要提交已知失败的状态。
- 提交后如果工作区还有改动，判断它属于下一个逻辑改动，还是应该合并进上一个 commit；不要留下未解释的残余改动。

## 每次提交的步骤

### 1. 确认仓库状态

```powershell
git rev-parse --show-toplevel
git status --short
git branch --show-current
```

如果输出显示正在 merge、rebase、cherry-pick、revert，或 `git diff --name-only --diff-filter=U` 有内容，停止自动提交，先处理冲突。

### 2. 确认改动范围

```powershell
git diff --stat
git diff --cached --stat
```

改动较大时不要一次性读取完整 diff，先用 `--stat` 看范围，再按文件查看关键部分。

提交前确认没有：

- `.env`、`.env.local` 等环境变量文件
- 私钥、证书私钥、`credentials.json`、`secrets.*`
- `.npmrc`、`.pypirc`、`.netrc`、`.git-credentials`
- 构建产物、依赖目录、临时文件、大体积二进制文件

### 3. 只暂存本次改动

```powershell
git add -- path/to/file1 path/to/file2
```

- 一个 commit 只放一个逻辑改动；有多个改动时分开 stage、分开提交。
- 只有确认工作区所有改动都属于同一个逻辑改动时，才使用 `git add -A`。
- 不要用 `git add -p` 或 `git add -i`，它们需要交互输入。
- 检查暂存结果：`git diff --cached --name-only`。

### 4. 写提交信息

格式：

```text
<type>(<scope>): <summary>

- 具体改动 1
- 具体改动 2
```

- `type` 用 `feat`、`fix`、`docs`、`style`、`refactor`、`perf`、`test`、`build`、`ci`、`chore`、`revert`。
- `scope` 写受影响的模块、目录或功能区，可省略。
- `summary` 用一句话说清做了什么，不超过 72 个字符，结尾不加句号。
- 正文用列表写出实际改动，而不是“更新代码”“修复问题”“优化逻辑”这类空话。
- 语言跟随仓库最近 20 条提交；无法判断时用中文，`type` 和 `scope` 保持英文。
- 用户可见的行为变化、错误提示、边界条件优先写进正文。

示例：

```text
feat(skills): 新增改动自动提交技能

- 新增 auto-git-commit 技能与提交脚本
- 每次提交后按当前分支推送到 SSH remote
- 拦截 .env、私钥等敏感文件，冲突时停止自动提交
```

### 5. 提交并推送

优先使用脚本：

```powershell
$details = @'
- 新增 auto-git-commit 技能与提交脚本
- 每次提交后按当前分支推送到 SSH remote
'@

powershell -NoProfile -ExecutionPolicy Bypass -File "<skill-dir>\scripts\auto-commit.ps1" `
  -Message "feat(skills): 新增改动自动提交技能" `
  -Details $details `
  -Paths "path/to/file1","path/to/file2"
```

本机脚本路径为 `d:\project\skills\.trae\skills\auto-git-commit\scripts\auto-commit.ps1`，安装到其他位置时替换 `<skill-dir>`。

脚本默认提交后推送；只提交不推送时加 `-NoPush`。省略 `-Paths` 会暂存全部改动，只在确认所有改动属于同一个逻辑改动时使用。

脚本不可用时，用等价的原生命令：

```powershell
git add -- path/to/file1 path/to/file2
git commit -m "feat(scope): 摘要" -m "- 具体改动 1`n- 具体改动 2"
git push
```

没有上游分支时：

```powershell
git push -u origin <branch>
```

### 6. 检查结果

```powershell
git log -1 --stat
git status --short
```

确认：

- 最新提交包含预期的文件和改动
- 提交信息能看懂改了什么
- 工作区没有意外残留
- 推送成功，或已明确记录推送失败原因

## 推送规则

- 使用仓库现有 remote，不修改 remote URL，不改 SSH 配置（`~/.ssh/config`，Windows 下通常是 `C:\Users\<user>\.ssh\config`）。
- SSH 仓库（`git@host:repo`、`ssh://...`）的主机别名和密钥由 SSH 配置提供；不要在命令里硬编码密钥。
- 当前分支有上游时执行 `git push`；没有上游时执行 `git push -u <remote> <branch>`。
- 优先使用名为 `origin` 的 remote；没有 `origin` 时使用第一个 remote。
- 推送前可用 `ssh -G github.com` 确认主机、用户和密钥来自 SSH 配置；不要把密钥路径硬编码进 Git 命令。
- detached HEAD、没有 remote、推送被拒绝时，保留本地提交并明确报告，不要 force push。
- 网络超时、连接重置时，先按 `proxy-autodetect` 技能检查本机代理；SSH 仓库不要静默改成 HTTPS remote。

## 失败处理

| 情况 | 处理 |
|---|---|
| 没有改动 | 跳过，不创建空提交 |
| 敏感文件 | 停止提交，移出暂存区，报告文件路径 |
| merge/rebase/cherry-pick/revert 中 | 停止，先处理操作 |
| 有未解决冲突 | 停止，先解决冲突 |
| pre-commit hook 失败 | 修复问题后重新提交；不要用 `--no-verify` |
| Git 用户身份未配置 | 报告并询问，不擅自修改全局 `user.name`、`user.email` |
| 提交成功但推送失败 | 保留本地提交，报告 remote、分支和错误摘要 |
| 不是 Git 仓库 | 报告并询问是否初始化，不擅自 `git init` |

## 安全边界

- 不提交密钥、令牌、密码、私钥、环境变量文件。
- 不使用 `--amend`、`git rebase`、`git reset --hard` 或 force push，除非用户明确要求。
- 不修改 Git 配置、remote 地址或 SSH 配置。
- 不跳过 hooks；hook 失败说明提交前检查没通过。
- 不把无关改动、生成物或大文件顺手带进提交。
- 自动提交不等于自动部署；推送后在回复中说明提交哈希、分支和推送状态。
