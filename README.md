# Playable Instruments for Project Zomboid B42.20

仓库包含两个面向《僵尸毁灭工程》Build 42.20 的独立乐器模组。

## Playable Instruments（兼容原 `PlayableGuitar` ID）

- 装备受支持的原版乐器，或站到原版钢琴家具旁，按游戏“互动”键（默认 `E`）打开演奏界面。
- 功能和弦模式提供 12 个大调和 I、ii、iii、IV、V、vi、vii° 七个调内功能；切调后和弦名称与实际音高会一起转调。
- 单音模式提供两个八度的 24 个半音，并按乐器音域显示（例如贝司 C2–B3、长笛 C4–B5）。
- 木吉他、电吉他、班卓琴、键盘吉他和钢琴支持和弦；电贝司、小提琴及所有管乐只开放单音模式。
- 和弦用数字键 `1`–`7`；单音用 `1`–`0`、`-`、`=`，并可切换八度。界面上的和弦/音符按钮也可直接点击。
- 每种乐器都有独立原创合成音色。每次演奏都会立即发声、显示动作、吸引僵尸，并通过服务器校验后同步给附近玩家。

支持的原版物品为：

- `Base.GuitarAcoustic`、`Base.GuitarElectric`、`Base.GuitarElectricBass`
- `Base.Banjo`、`Base.Keytar`、`Base.Violin`
- `Base.Flute`、`Base.Saxophone`、`Base.Trumpet`
- `Base.Harmonica`、`Base.Whistle`、`Base.Whistle_Bone`
- 原版 `Piano` / `Grand Piano` 家具组件

完整逐项开发和测试状态见 [`docs/instruments.md`](docs/instruments.md)。模组目录和 ID 仍保留为 `PlayableGuitar`，已有存档及服务器配置无需改 ID。

## Playable Drums

- 用 `Base.TreeBranch2`（树枝）和任意带 `SharpKnife` 标签的刀雕刻两根原版鼓锤。
- 手持 `Base.Drumstick` 靠近原版底鼓、通鼓或军鼓，按游戏的“互动”键（默认 `E`）打开鼓组界面。
- 自动模式可以持续循环基础节奏、摇滚节奏或鼓过门；手动模式用数字键分别敲击鼓组件。
- 演奏时会显示敲击动画和双鼓锤手部模型。
- 鼓声会吸引僵尸，并支持多人游戏声音同步。
- 包含简体中文和英文文本。

## 安装

按需将整个 `PlayableGuitar` 和/或 `PlayableDrums` 文件夹复制到：

- Windows：`%UserProfile%\Zomboid\mods\`
- macOS/Linux：`~/Zomboid/mods/`

然后在主菜单的“模组”中启用对应模组。Build 42 还需要在存档的“更多选项 → 模组”中为该存档启用它。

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

该检查会同时验证吉他与鼓模组的目录、JSON、音频、配方关键字段和 Lua 文件基本结构。吉他的 Kahlua 行为测试位于 `tests/test_guitar_*.lua`，实机测试伴随模组位于 `dev/PlayableGuitarTest`。
