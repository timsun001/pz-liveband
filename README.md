# Playable Drums for Project Zomboid B42.20

这是一个面向《僵尸毁灭工程》Build 42.20 的小型模组。

- 用 `Base.TreeBranch2`（树枝）和任意带 `SharpKnife` 标签的刀雕刻两根原版鼓锤。
- 手持 `Base.Drumstick` 靠近原版底鼓、通鼓或军鼓，按游戏的“互动”键（默认 `E`）打开鼓组界面。
- 自动模式可以持续循环基础节奏、摇滚节奏或鼓过门；手动模式用数字键分别敲击鼓组件。
- 演奏时会显示敲击动画和双鼓锤手部模型。
- 鼓声会吸引僵尸，并支持多人游戏声音同步。
- 包含简体中文和英文文本。

## 安装

将整个 `PlayableDrums` 文件夹复制到：

- Windows：`%UserProfile%\Zomboid\mods\`
- macOS/Linux：`~/Zomboid/mods/`

然后在主菜单的“模组”中启用 `Playable Drums`。Build 42 还需要在存档的“更多选项 → 模组”中为该存档启用它。

## 使用

1. 打开制作界面，在“雕刻”分类中制作“雕刻鼓锤”。
2. 将鼓锤装备到任意一只手，并走到已摆放的鼓组附近。
3. 按“互动”键（默认 `E`）打开鼓组演奏界面；任意底鼓、通鼓或军鼓组件都可以触发。
4. 自动模式：选择一种节奏并点击“开始循环”，再次点击可停止。
5. 手动模式：按 `1` 底鼓、`2` 军鼓、`3` 通鼓、`4` 踩镲；音符会立即响应，不会等待上一段击鼓动画结束；按 `E` 或 `Esc` 退出界面。

## 已适配的原版鼓

| 鼓 | 原版物品 | 世界精灵 |
|---|---|---|
| 底鼓 | `Base.Mov_KickDrum` | `recreational_01_64` |
| 通鼓 | `Base.Mov_TomDrum` | `recreational_01_65` |
| 军鼓 | `Base.Mov_SnareDrum` | `recreational_01_69` |

其他模组可以在客户端 Lua 中调用：

```lua
PlayableDrums.registerDrumSprite("your_tileset_01_0", "tom")
```

第二个参数可为 `kick`、`tom` 或 `snare`。

## 开发验证

在仓库根目录运行：

```bash
python3 tools/validate_mod.py
```

该检查会验证模组目录、JSON、音频、配方关键字段和 Lua 文件的基本结构。最终仍建议在 B42.20 中以新存档和多人服务器各做一次实机验证。
