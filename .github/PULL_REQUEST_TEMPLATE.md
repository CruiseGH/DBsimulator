## 变更摘要
<!-- 简要说明本次 PR 做了什么、解决了什么问题，以及对应的阶段/模块（如 2A 保险柜商店 / 2B 模块化骨架 / Bug 修复等） -->

## 改动范围
- [ ] 核心逻辑 / 数据与奖池（`scripts/core/`、`scripts/autoload/`）
- [ ] 3D 场景与工位交互（`scenes/`、`scripts/machine/`、`scripts/table/`、`scripts/ticket/`）
- [ ] UI / 镜头 / 音效与特效（`scripts/ui/`、`scripts/camera/`、`scripts/audio/`、`scripts/effects/`）
- [ ] 测试 / CI / 项目配置（`scripts/ci/`、`.github/`、`project.godot`）

## 自检清单
- [ ] 严格遵守 `AGENTS.md`（Godot 4.3+、纯 GDScript、完整静态类型标注、无 Godot 3 旧 API）
- [ ] 跨模块通信仅通过 `EventBus` / `GameState`
- [ ] 本地已通过 Godot 4.3 Headless 校验与单元测试
- [ ] 未提交 `.godot/` 编辑器缓存或本地日志文件

## 验证方式
<!-- 贴出本地测试命令输出，或界面/交互变更的简短验证说明 -->
```bash
godot --headless --path . --script res://scripts/ci/validate_project.gd
godot --headless --path . --script res://scripts/core/test_deal_pool.gd
```
