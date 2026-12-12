# 来源与修改记录

## 上游

- github/awesome-copilot 的 git-commit 技能（MIT）
  https://github.com/github/awesome-copilot/tree/main/skills/git-commit
  许可证见同目录 `LICENSE`
- LobeHub auto-commit（Thrizzacode）的自动提交流程参考
  https://lobehub.com/skills/thrizzacode-nihongo-ai-tutor-auto-commit
- Claude Code 的提交命令与提交信息生成实践
  https://github.com/anthropics/claude-code

## 本地修改

- 触发方式从“用户要求提交”改为“每次完成一个逻辑改动后自动提交”
- 增加提交后推送到当前分支上游的行为，使用仓库现有 SSH remote 和 `~/.ssh/config`
- 增加敏感文件拦截、merge/rebase/cherry-pick/revert 状态检测、未解决冲突检测、空改动跳过
- 提交信息要求写出具体改动，而不是泛化的“更新代码”“修复问题”
- 删除 PR 创建、交互确认、amend/rebase 等不适合自动流程的能力
- `scripts/auto-commit.ps1` 为本地实现，不是上游代码的直接复制

修改日期：2026-12-05
