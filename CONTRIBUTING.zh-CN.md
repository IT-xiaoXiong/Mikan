# 参与蜜柑的开发

[首页](README.zh-CN.md) · [English](CONTRIBUTING.md) · **简体中文**

欢迎用中文或英文反馈问题、提交补丁。

## 怎样反馈动作问题

写下操作手势、光标停下的位置、小猫实际做了什么，以及你希望它怎样反应。请附上版本、显示器布局和刷新率、输入设备、猫咪和尺寸。脚底打滑或突然转身的问题，用短视频很容易看清。提交前请裁掉私人窗口和通知。

## 怎样修改代码

1. 选一个具体行为，先复现。通过[架构说明](docs/zh-CN/architecture.md)找到负责它的代码。
2. 修改前跑一次 `./test.sh`。修复动作时，在[运动测试](Tests/MotionTests.swift)中加入一条能够稳定复现问题的输入轨迹。
3. 运行 `./test.sh`、`./build.sh` 和 `python3 scripts/verify.py`。涉及画面或输入时，在 Mac 上执行对应的[图形测试](docs/zh-CN/development.md)，有条件可附上前后对比。
4. 提交时说明行为变化、已测场景和未覆盖范围。界面或操作变化时同步更新两种语言的文档。

## 分支、提交和发布

[GitHub](https://github.com/IT-xiaoXiong/Mikan) 是集成入口，[Gitee](https://gitee.com/it-xiaoxiong/Mikan) 同步稳定代码和发行版。两边都可提问题。在其中一处提变更即可，维护者统一合并。

- `main` 保持可发版。每个功能从最新的 `main` 拉一条短分支，完成测试和评审后合并，合并后删除短分支。无需维护长期的 `develop`。
- 分支按改动命名，例如 `feat/paw-timing`、`fix/tail-jitter`、`docs/installation` 或 `chore/release-1.7.0`。修复紧急问题也从最新的 `main` 开短分支。
- 提交用 `类型(范围): 简述`，例如 `fix(motion): 让后退时的支撑爪保持落点`。一次提交只做一件事。提交前用 `git diff --cached --check` 核对改动和作者邮箱。
- 贡献者向 `main` 发起 PR，说明影响范围和实测结果。维护者可压缩合并，也可快进合并已整理好的提交。若 Gitee 有独立提交，先取回评审，再同步。不要强推、重写已发布历史或移动版本标签。
- 仅在通过检查的 `main` 提交上打带注释的 `vX.Y.Z` 稳定标签。两个远端使用相同提交和标签对象。按[发版流程](docs/zh-CN/updates.md)在 GitHub 发布一次，检查 Gitee 自动同步结果。

```sh
git switch main
git pull --ff-only origin main
git switch -c fix/tail-jitter
```

## 需要守住的边界

- 动作计算独立于 AppKit 和帧率。检查缓慢靠近、后退、转身、睡眠中点击和醒后的第一步。
- 保持猫咪编号和 Swift 与 Metal 的数据布局兼容。新猫咪要用骨架生成预览，并检查最大和最小尺寸。
- 新增或改动猫型、毛色、异瞳、配饰或动作时，必须按[特性联动同步清单](docs/zh-CN/feature-sync-checklist.md)与 [AGENTS.md](AGENTS.md) 同步更新捏猫工坊与顶部乐园，确保契约测试通过。
- 保持本地运行和鼠标穿透。不要提交指针记录、私人参考照、第三方游戏素材或签名材料。
- 文档和媒体加入 [verify.py](scripts/verify.py) 中的公开文件清单。使用相对链接，方便克隆仓库后离线浏览。打包脚本只改写发行源码包内的演示链接。

请只提交有权按[项目许可](LICENSE)分享的素材和代码。保留版权及许可声明后，允许非商业修改和分发。
