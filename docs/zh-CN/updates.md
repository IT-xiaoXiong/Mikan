# 更新与分发

[首页](../../README.zh-CN.md) · [English](../en/updates.md) · **简体中文** · [开发指南](development.md)

## 用户选项

打开菜单栏爪印下的「版本与更新」。「检查更新…」只检查一次。三种模式互斥，分别为关闭、仅提醒、自动下载并在退出时安装。默认关闭。切回关闭后不再安排新的定时检查。若此前已有更新准备好安装，退出时仍可能完成替换。Sparkle 允许发起新检查时，可以手动打开更新对话框。

[更新菜单](../../Sources/Mac/Updates.swift)通过 [Sparkle](https://sparkle-project.org/documentation/) 管理下载和安装，和动画循环分开。开启后默认每天检查一次。请求会访问 GitHub，不发送鼠标信息、GitHub 令牌或可选的系统概况。可以从 [GitHub Releases](https://github.com/IT-xiaoXiong/Mikan/releases) 手动下载。离线版只保留浏览器入口。

仓库私有、尚未发布或更新源不可访问时，在线检查可能报错。浏览器已登录也不会让 Sparkle 获得访问权限。自动分发需要可以匿名读取的清单和对应安装包，应用里不放访问凭据。尚未集成更新功能的旧版需要先手动安装一次。

## 维护者发版

1. 在 [Info.plist](../../Resources/Info.plist) 中递增构建号和显示版本，核对更新记录，运行 `python3 scripts/package.py`。这一步从源码包重建，不需要私钥。
2. 在持有密钥的 Mac 上运行 `python3 scripts/appcast.py`。[签名脚本](../../scripts/appcast.py)校验文件摘要，核对钥匙串中的公钥与应用内公钥，给 ZIP 和清单签名，再验证两个签名。私钥保存在登录钥匙串，账户名为 `local.mikan.cursorpet.sparkle`。请妥善保留独立的安全备份，避免将签名凭据写入源码或 CI。
3. 获准发布后，使用标签 `vX.Y.Z`，上传 `dist/signed/vX.Y.Z/` 中的 `appcast.xml` 和 `Mikan-macOS-arm64.zip`，并附上 `dist/public/` 内对应的源码包和校验值。清单从最新稳定版获取，包地址固定到对应的版本标签。签名后不要再编辑这两个文件。上述脚本不会自动发布。

[SDK 准备脚本](../../scripts/sparkle.sh)校验指定版本的上游压缩包。二进制应用保留 `Contents/Resources/Sparkle-LICENSE`。更新清单须有签名并匹配应用标识，安装包在解压前验签。Sparkle 更新签名和 Apple Developer ID 签名、公证彼此独立。自行分发的分支应配置自己的应用标识、仓库地址、钥匙串账户和公钥，或使用 `--offline` 构建。

## 不发布也能测试

在已登录的 Mac 桌面执行以下命令。[测试脚本](../../scripts/test_update.py)只使用回环地址、独立的应用标识、一次性密钥和两个临时版本。[测试程序](../../Tests/UpdateProbe.swift)操作实际菜单，检查首次启动默认关闭自动更新，并验证退出时完成应用替换。新版测试应用会重新启动，检查之前写入的猫咪昵称能否按原编号读回。两项反向测试检查被修改的文件会遭到拒绝，原测试应用的版本和签名保持完好。

```sh
python3 scripts/test_update.py
python3 scripts/test_update.py --tamper feed
python3 scripts/test_update.py --tamper archive
```
