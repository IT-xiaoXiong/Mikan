# 更新与分发

[首页](../../README.zh-CN.md) · [English](../en/updates.md) · **简体中文** · [开发指南](development.md)

## Windows 更新提醒

可选的 [Windows 检查器](../../Windows/updates.c)优先读取 GitHub 发行信息，失败或数据不可用时再查 Gitee。[版本检查](../../Windows/version.h)要求正式三段版本号及当前架构对应的完整安装包名，找不到时再检查同架构的便携 ZIP。有效响应显示没有更新时结束检查。应用只打开预设的项目发行页，用户自行下载，退出后运行安装向导或替换便携版。QA 窗口测试不会查询更新。

## macOS 选择来源

在**爪印 → 版本与更新**里点「检查更新…」可以单次查询。后台检查默认关闭。选择「仅提醒新版本」或「自动下载，退出时安装」后，[Sparkle](https://sparkle-project.org/documentation/) 每天检查一次。切回关闭会停止下次定时检查。已经准备就绪的更新仍可能在退出时安装。

| 更新来源 | 检查时的行为 |
| --- | --- |
| 自动（GitHub 优先） | 先查 GitHub。遇到网络问题或未发现新版，再查一次 Gitee。签名失败不会触发换源。 |
| 仅 Gitee | 从 Gitee 读取清单并下载应用。适合难以访问 GitHub 的网络。 |
| 仅 GitHub | 只使用 GitHub 的稳定发行版。 |

[更新菜单](../../Sources/Mac/Updates.swift)记住来源，和后台开关分开。检查更新不发送输入、系统概况或账号凭据。两个站点提供同一个应用包。离线版仅提供[国内下载](https://gitee.com/it-xiaoxiong/Mikan/releases)和 [GitHub 下载](https://github.com/IT-xiaoXiong/Mikan/releases)入口。1.7.0 之前的更新器只有 GitHub 来源，连不上时先手动安装一次。覆盖应用不会重置本地昵称。macOS 可能要求重新授权辅助功能。

## 维护者配置

[同步工作流](../../.github/workflows/gitee.yml)只在主仓库执行。GitHub Actions 的 `gitee-sync` 环境仅允许 `main` 分支和 `v*` 标签。用 Gitee 的仓库级令牌只授权 `it-xiaoxiong/Mikan`，勾选 `projects` 和平台必选项。到期前更换令牌，验证同步后撤销旧令牌。使用 GitHub CLI 的隐藏提示输入，不要写入命令、Git 地址、应用或源码。

```sh
gh secret set GITEE_TOKEN --env gitee-sync --repo IT-xiaoXiong/Mikan
```

日常合并到 GitHub 的 `main` 后，[同步脚本](../../scripts/mirror.py)自动快进 Gitee 的 `main`。如果这次提交更换了签名清单，等发行版附件可用再推进 Gitee。功能分支、草稿和预发行版不参与同步。Gitee 上有独立提交时，先取回评审并合并到 GitHub。不要强制同步。

## 发布稳定版

1. 在 [Info.plist](../../Resources/Info.plist) 同时递增版本和构建号，更新记录，在 Mac 上运行 `python3 scripts/test_mirror.py` 和 `python3 scripts/package.py`。打包会从公开源码重建，执行测试和校验。
   在 [Windows 构建环境](../../Windows/README.zh-CN.md)准备好工具和 PD 后，退出正在运行的 Windows 版，再执行 `python3 scripts/windows_release.py`。它编译两个架构、实测窗口和隔离安装向导，生成两份便携 ZIP 和两个当前用户安装包，并分别计算校验值。Windows 暂时手动升级。签名前若输入或归档有变，需要重新打包。
2. 在签名 Mac 运行 `python3 scripts/appcast.py`。[签名脚本](../../scripts/appcast.py)核对源码包和钥匙串中的公钥，为同一应用 ZIP 和两份清单签名并验签。写入 `updates/gitee.xml` 后，脚本按[相同打包规则](development.md)重建精简源码包并刷新校验值。复查并提交更新清单，合并到 `main`，检查通过后打带注释的稳定标签。不要改动签名后的附件。
3. 参照下方命令，先检查两个远端。将标签和主分支推到 GitHub，等检查通过，再发布 GitHub 稳定版并附上这九个文件。用本次版本替换示例值。

```sh
tag=v$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
git tag -a "$tag" -m "Mikan $tag"
python3 scripts/sync.py --tag "$tag"
git push --atomic origin main "refs/tags/$tag"
# 等待 GitHub Actions 的 Check Mikan 通过，复查发行说明后继续
gh release create "$tag" --verify-tag --latest --title "Mikan $tag" --notes-file release-notes.md \
  dist/signed/"$tag"/{Mikan-macOS-arm64.zip,Mikan-Windows-arm64.zip,Mikan-Windows-x64.zip,Mikan-Windows-arm64-Setup.exe,Mikan-Windows-x64-Setup.exe,Mikan-source.zip,SHA256SUMS,appcast.xml,gitee.xml}
```

4. 查看 [Sync Gitee](https://github.com/IT-xiaoXiong/Mikan/actions/workflows/gitee.yml)。它核对标签、版本、六个包的 SHA-256 和签名清单中的下载地址。同步发行说明后，依次上传 macOS 应用、Windows 安装程序、Windows 便携包、`SHA256SUMS`、`gitee.xml` 和源码包。补发时先核对已有附件。全部附件经匿名下载逐一比对通过后才快进主分支。GitHub 使用最新稳定版的 `appcast.xml`，Gitee 使用 `main` 上的 `updates/gitee.xml`。两个清单都指向相应站点的固定版本。
5. 若中断，在 GitHub Actions 选择 `Sync Gitee → Run workflow → main`，填同一标签补发。留空只同步普通提交。已有附件内容不符、标签冲突或分支分叉时停止并调查。用 `python3 scripts/mirror.py --tag "$tag"` 在最新主分支只读复查。若 Actions 不可用，可在附件已就绪后用[本地脚本](../../scripts/sync.py)加 `--tag "$tag" --push` 推送两个远端的分支和标签。该命令不上传附件。

[SDK 准备脚本](../../scripts/sparkle.sh)校验指定版本的压缩包。应用包含 `Contents/Resources/Sparkle-LICENSE`。客户端要求已签名且匹配应用标识的清单，解压前验证安装包签名。私钥保留在登录钥匙串的 `local.mikan.cursorpet.sparkle` 账户，单独安全备份，不上传 CI。Sparkle 签名不能替代 Apple Developer ID 签名或公证。自行分发时请使用自己的应用标识、地址、钥匙串账户和公钥，或选择 `--offline`。

勾选手动任务的 `sync_description` 时，只把 GitHub 的公开简介复制到 Gitee。此操作与发布和同步代码分开。

## 不发布也能测试

在已登录的 Mac 桌面执行以下命令。[测试脚本](../../scripts/test_update.py)在回环地址提供两份清单，使用独立的应用标识和一次性密钥。[测试程序](../../Tests/UpdateProbe.swift)操作实际菜单，验证换源、退出安装、重启后保留昵称以及篡改时保留旧版。镜像测试使用临时 Git 仓库和模拟附件。

```sh
python3 scripts/test_mirror.py
for route in primary github gitee fallback stale manual both-down; do
  python3 scripts/test_update.py --route "$route" || exit 1
done
python3 scripts/test_update.py --tamper feed
python3 scripts/test_update.py --tamper archive
python3 scripts/test_update.py --route fallback --tamper feed
python3 scripts/test_update.py --route gitee --tamper archive
```
