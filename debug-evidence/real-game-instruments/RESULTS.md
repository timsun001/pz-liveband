# B42.20.4 全乐器真实联机测试

- 时间：2026-08-31 22:47–22:49（Asia/Shanghai）
- 游戏：Project Zomboid `42.20.4 b0bbce05d5`
- 环境：本机非 Steam 专用服务器 + 独立真实客户端，`DoLuaChecksum=true`
- 模组：`PlayableGuitar`（兼容 ID，显示名 Playable Instruments）+ `PlayableGuitarTest`
- 服务端脚本校验和：`d0640798fa4b67fe55a8173c067620b0`
- 原版钢琴识别：`recreational_01_8`，来自实时 B42 tile `CustomName` 属性

## 逐项结果

每一行的“通过”均代表：服务器权威发放/世界对象识别、原版装备流程、`E` 交互界面、正确复音/单音策略、最低与最高音、可见 Loot 动作、服务端独立校验，以及两个相隔 6 tick 的重复音全部通过。

| 乐器/对象 | 策略 | 结果 |
|---|---|---|
| `Base.GuitarAcoustic` | 和弦 + 单音 | 通过 |
| `Base.GuitarElectric` | 和弦 + 单音 | 通过 |
| `Base.GuitarElectricBass` | 仅单音 | 通过 |
| `Base.Banjo` | 和弦 + 单音 | 通过 |
| `Base.Keytar` | 和弦 + 单音 | 通过 |
| `Base.Violin` | 仅单音 | 通过 |
| `Base.Flute` | 仅单音 | 通过 |
| `Base.Saxophone` | 仅单音 | 通过 |
| `Base.Trumpet` | 仅单音 | 通过 |
| `Base.Harmonica` | 仅单音 | 通过 |
| `Base.Whistle` | 仅单音 | 通过 |
| `Base.Whistle_Bone` | 仅单音 | 通过 |
| `World.Piano`（原版钢琴家具） | 和弦 + 单音 | 通过 |

## 联机与持久化结果

- 服务器独立验证了 57 次演奏；复音乐器包含和弦事件，单音乐器的和弦调用被客户端和服务端共同拒绝。
- 客户端完成一次干净断线重连；重连后 12 种手持物品各恰好一件，无重复发放。
- 重连对象连续稳定 360 tick，无丢失或陈旧对象。
- 客户端和服务端日志中没有 `PlayableGuitarTest [FAIL]`、模组 Lua 错误或缺失模组声音事件。
- 启动日志中的 Fluid、Mannequin、map meta、SpriteConfig 等警告来自未修改的 B42.20.4 本体内容，与本模组无关。

## 截图

![全乐器实机套件最终通过界面](2026-08-31-full-instrument-suite-pass.png)

截图底部调试控制台显示最终重连稳定性通过；中央为真实游戏内的 Playable Instrument 界面。
