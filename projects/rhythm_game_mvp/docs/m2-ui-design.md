# M2 UI 切片设计：入场、菜单与 HUD

## 范围与边界

本切片只验证游戏 UI 状态机和逐像素视觉层：自动入场、标题、选曲、游玩 HUD、暂停和结算。它不接入 TF/BMP/SDRAM/HDMI 顶层，不替换 M1 的判定核心，也不代表板端实现完成。

## 状态机

```text
INTRO --自动(500 ms)--> TITLE --start--> SELECT --start--> PLAY
                               SELECT --next--> SELECT（切换曲目卡）
PLAY --pause--> PAUSE --pause--> PLAY
PLAY --game_finished--> RESULT --start--> SELECT
```

`start`、`next`、`pause` 均为去抖后的单时钟脉冲。M1 的四键判定输入仍属于游戏核心，不复用为 UI 命令；板级接入时可由菜单模式下的按键映射或拨码/独立按键产生这些命令。

## 模块树

```text
M1 rhythm_game_core ── score/combo/finished ─┐
UI 按键映射 ── cmd_start/cmd_next/cmd_pause ─┼─ rhythm_m2_ui_controller
                                              │       └─ ui_state, selected_song, ui_time_ms
像素 x/y + 帧边界快照 ─────────────────────────┴─ rhythm_m2_ui_renderer ── RGB888
```

## 端口定义

| 模块 | 输入 | 输出 | 职责 |
|---|---|---|---|
| `rhythm_m2_ui_controller` | `clk`、`rst_n`、三条 UI 命令、`game_finished` | `ui_state[2:0]`、`selected_song`、`ui_time_ms` | 50 MHz 游戏域状态机与入场计时。|
| `rhythm_m2_ui_renderer` | 像素坐标、UI 快照、分数/连击/判定统计 | `red/green/blue` | 320×240 模型下逐像素合成，不用帧缓存。|

`rhythm_m2_ui_controller` 属于 50 MHz 游戏域；未来 HDMI 顶层接入时，
`ui_state`、曲目、时间和统计量必须在像素域帧边界锁存为同一份快照后才送入
渲染器，不能把当前游戏域寄存器直接跨时钟连接。当前 testbench 是单时钟
功能验证，故不把该 CDC 包装器误当作已经完成。

## 寄存器表

| 寄存器 | 位宽 | 复位值 | 更新条件 |
|---|---:|---:|---|
| `ui_state` | 3 | `INTRO` | 状态迁移。|
| `selected_song` | 1 | 0 | `SELECT` 状态收到 `cmd_next`。|
| `ui_time_ms` | 16 | 0 | 1 ms 时基；切换状态时清零。|
| `ms_divider` | 32 | 0 | 由 `CLK_HZ` 参数分频。|

## 渲染验收

testbench 必须断言全部状态迁移，并分别导出 INTRO、TITLE、SELECT、PLAY、PAUSE、RESULT 的 320×240 BMP。画面使用点阵字、曲目卡片、轨道、下落音符块和 COMBO HUD；这些是 UI 原型，不代表最终玩法或 HDMI 板测结论。
