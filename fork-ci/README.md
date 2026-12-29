# Windows 和 macOS 后端维护

[后台构建](https://github.com/SixMonthFly/Claude-Cage/actions/workflows/backend.yml) · [官方稳定版](https://github.com/Lee-xeo/Claude-Cage/releases/latest)

`backend` 是本仓库默认分支，基于官方 v0.2.9。只修改 Cloudflare 出口回显地址及其测试。同一代理访问不同目标时，外部网站可能看到不同的来源地址。此改动不会改变 DNS、代理策略或第三方路由，也不能保证所有流量具有同一来源 IP。

## 更新流程

每天 01:27 UTC 检查上游最新正式版。推送到 `backend` 也会触发集成。已有同一分支提交和同一稳定版提交的有效构建包时，定时任务跳过重复编译。公开仓库连续 60 天没有活动时，GitHub 可能停用计划任务，请在 Actions 页检查并重新启用。

可在 Run workflow 选择 `stable` 合并最新正式版，选择 `main` 试跑官方开发分支，或选择 `pinned` 仅构建当前分支。合并只在临时工作区中发生。冲突会让构建失败，需人工处理。工作流只有读取权限，不写回分支，不推送安装包到设备。

两个平台独立构建，分别保存 60 天。Windows x64 提供 `cage.exe`、`SHA256SUMS` 和 `source.json`。Apple 芯片版提供 `cage-macos-arm64.tar.gz` 和校验文件。压缩包保留可执行权限，包含带本地临时签名的 `cage`、`SHA256SUMS` 和 `source.json`。元数据的 `signed=false` 表示没有发行签名。macOS 版本还会检查虚拟化权限和架构。

核对源提交、合并树、版本和文件哈希后再考虑升级。使用匹配版本的官方桌面端和资源文件。后端无官方签名，先保存工作、正常停止环境并备份原版。上线后确认静态地址和全部关键联网检查通过。官方更新可能覆盖本地后端。

## 在 Apple 芯片 Mac 上复现

准备 Xcode 命令行工具、PowerShell 7、Node.js 24、uv 和 `tools/tailnet/go.mod` 要求的 Go 版本。使用全新克隆运行以下命令。只构建当前分支时可跳过 PowerShell 准备步骤，此时不生成来源文件。

```bash
git clone -b backend https://github.com/SixMonthFly/Claude-Cage.git cage-test
cd cage-test
pwsh -NoProfile -File fork-ci/prepare.ps1 -Target stable -Platform macos-arm64
bash fork-ci/build-macos.sh
```

替换应用包内的后端会影响整个应用的签名。请先保存官方原版，在副本中替换后端，保留应用权限并重新签名。构建流程不更改已安装的应用。

## 在 Windows 上复现

在干净的临时克隆中，使用 Windows x64、PowerShell 7、Node.js 24、uv 和 `tools/tailnet/go.mod` 要求的 Go 版本。准备步骤可能留下未提交的合并，每次测试使用新工作区。

```powershell
git clone -b backend https://github.com/SixMonthFly/Claude-Cage.git cage-test
Set-Location cage-test
pwsh -NoProfile -File fork-ci/prepare.ps1 -Target stable
pwsh -NoProfile -File fork-ci/build.ps1
```

产物在 `_output/fork/backend`。测试覆盖代理转发、备用探测、回显解析和静态地址变化。测试不依赖个人订阅或真实客机。正式升级前还应在本机验证实际出口和异常断网。
