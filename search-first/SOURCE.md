# 来源与修改记录

## 上游

- 仓库：https://github.com/devrev/meerkat
- Commit：`f22123e86b9bd4fdb422864c8a1c16128d726081`
- 路径：`.claude/skills/search-first/SKILL.md`
- 许可证：MIT，见同目录 `LICENSE.md`

## 获取方式

只拉取指定 commit，不保留上游历史：

```powershell
git init <tmp>
git -C <tmp> remote add origin https://github.com/devrev/meerkat.git
git -C <tmp> fetch --depth 1 origin f22123e86b9bd4fdb422864c8a1c16128d726081
git -C <tmp> checkout FETCH_HEAD
```

## 本地修改

- 触发描述改为中英文，面向 Trae 的按描述自动触发
- 工具调用改为 Trae 环境可用的 `Grep`、`WebSearch`、`WebFetch`、`ToolSearch`、`Agent`
- 增加"先查仓库内已有实现"和"选定后最小验证"两个步骤
- 移除许可证兼容性评估（按使用要求）
- 删除上游的 `/search-first` 命令、`Task(researcher)`、`~/.claude/skills/` 等 Claude 专属引用
- 删除 Search Shortcuts、Integration Points 等与当前环境无关的段落
- 精简并重写示例、反模式，补充中英文输出模板
- 搜索触发改为主动执行，不依赖用户提醒；新增功能、工具函数或依赖前默认先搜

修改日期：2026-12-06
