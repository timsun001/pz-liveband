# Playable Instruments — PZ Animation Lab

这个开发模组直接使用 Project Zomboid B42.20 的 Human 骨架、`.x` 动画加载器、模型脚本、材质和深度缓冲，不启动服务器。

## 默认：轻量原生查看器

1. 启用 `PlayableGuitar` 与 `PlayableAnimationLab`。
2. 保持 `debug-options.ini` 中 `DebugScenario.ForceLaunch=false`。
3. 用 `-debug` 启动 PZ。查看器会在主菜单阶段自动打开，不创建存档。

控制：

- `F6`：切换动画。
- `F7`：切换吉他挂点/方向。
- `Space`：播放或暂停。
- `Left` / `Right`：逐帧。
- `Home`：回到第 0 帧。

`PlayableAnimationLab_Viewer.lua` 中的 `capturePlan` 可批量指定动画、模型、时间比例和视角。每次启动会自动将确定性截图写入 `~/Zomboid/Screenshots/`。正式木吉他使用已通过滚转扫描的 `Y=+60°` 挂点，使音板朝角色前方而不是朝天空。

## 可选：世界内烟测

需要验证 AnimNode、TimedAction、装备和 K 键正式会话路径时：

1. 将 `PlayableAnimationLab_Viewer.AUTO_LAUNCH` 临时设为 `false`。
2. 将 `DebugScenario.ForceLaunch` 临时设为 `true`。
3. 用 `-debug` 启动 PZ。

场景会关闭僵尸、自动装备木吉他、越过 `Click to Start`，然后运行与按 K 相同的正式会话路径。`F8` 可切换到世界内播放/暂停、动画和挂点面板。

完成世界烟测后，把两项配置恢复为默认值，避免影响普通调试启动。
