# 来源与修改记录

## 上游

- obra/superpowers 的 subagent-driven-development（MIT）
  https://github.com/obra/superpowers/blob/main/skills/subagent-driven-development/SKILL.md
- obra/superpowers 的 dispatching-parallel-agents（MIT）
  https://github.com/obra/superpowers/blob/main/skills/dispatching-parallel-agents/SKILL.md
  参考 commit：`22f0b463e7a5e579904dd6211a520321035526f7`
- Anthropic，Building multi-agent systems: When and how to use them（2026-01）
  https://websitemain.claude.com/blog/building-multi-agent-systems-when-and-how-to-use-them
- Claude Code 文档，Run agents in parallel
  https://code.claude.com/docs/en/agents
- Microsoft Copilot Studio，Multi-agent orchestration patterns and best practices
  https://learn.microsoft.com/en-gb/microsoft-copilot-studio/guidance/multi-agent-patterns
- 本项目 search-first 技能与项目记忆中的子 agent 约束

许可证：MIT，Copyright (c) 2025 Jesse Vincent，见同目录 `LICENSE`。

## 本地修改

- 触发描述改为中文优先，覆盖“复杂项目”“子 agent”“多 agent 协作”等说法
- 按 Trae Agent 工具的实际 `subagent_type` 重写角色选择，加入 browser_use 的短提示词约束和 computer_use 的短任务门槛
- 把本项目的 search-first 规则写进派发模板：新开发必须附 Search-First 记录，不适用场景要说明原因，并给出本地路径兜底
- 增加“子 agent 不得再派子 agent”的硬约束
- 增加父 agent 统一提交、并行任务不各自 commit / push 的规则，与 auto-git-commit 衔接
- 增加文件所有权、并行冲突检查、越界改动回滚和验证优先于摘要的规则
- 删除上游的 worktree、ledger、任务脚本、模型选择等当前环境没有直接对应物的流程
- 保留“按上下文边界拆，不按工作类型拆”“并行只用于独立任务”“父 agent 负责验收”的核心思路
- 补充成本边界：多 agent 通常比单 agent 多 3-10 倍 token

修改日期：2026-12-06
