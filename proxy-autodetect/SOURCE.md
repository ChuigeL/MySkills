# 来源与说明

## 参考

- proxychains skill（2025Emma）：网络失败时自动给命令套代理的思路
  https://github.com/2025Emma/vibe-coding-cn/tree/main/i18n/zh/skills/proxychains
- clash-doctor（majiayu000）：Clash / mihomo 本地代理诊断思路
  https://github.com/majiayu000/claude-arsenal
- PSWinOps `Get-ProxyConfiguration.ps1`：Windows WinINET / WinHTTP / 环境变量三层代理检测思路
  https://www.powershellgallery.com/packages/PSWinOps/0.0.9
- Claude Code 企业代理文档：`HTTP_PROXY`、`HTTPS_PROXY`、`NO_PROXY` 的用法
  https://code.claude.com/docs/en/corporate-proxy

## 本地实现

`scripts/find-proxy.ps1` 为本地实现，不是上游代码的直接复制。它只读取配置、检查回环端口、验证候选，不写注册表、系统代理或 Git 全局配置。

## 验证记录

在 Windows + PowerShell 5.1 下测试：

- 能读取 WinINET 系统代理和 Git 全局代理
- 能发现正在监听的常见本地端口和代理进程
- 会用 `curl.exe`（优先）或 `Invoke-WebRequest` 对候选做一次真实请求
- 代理端口在监听但测试目标失败时，`recommended` 返回空，不会把不可用代理当成可用

## 边界

- 只探测回环地址和固定常见端口，不扫描局域网
- 不执行 PAC 脚本，只报告 `AutoConfigURL`
- 不处理 SSH 仓库的代理；SSH 需要单独的 `ProxyCommand`
- 代理是否可用最终取决于代理客户端本身和它的规则
