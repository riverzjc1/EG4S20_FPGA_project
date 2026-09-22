# M2 UI 状态机与渲染回归（ModelSim）

- 日期：2026-09-22
- 仿真位置：纯英文临时目录 `C:\Users\sanduo\AppData\Local\Temp\rhythm_m2_ui_sim_20260922_v4`
- 被测模块：`rhythm_m2_ui_controller`、`rhythm_m2_ui_renderer`
- 时基参数：`CLK_HZ=50_000_000`、`INTRO_MS=4`（缩短入场时长，仅用于回归加速）

## 覆盖结果

按如下顺序驱动单周期 UI 命令并检查状态：

```text
INTRO -> TITLE -> SELECT -> PLAY -> PAUSE -> PLAY -> RESULT -> SELECT
```

ModelSim 编译与仿真均为 `Errors: 0, Warnings: 0`，控制台结论：

```text
PASS: M2 UI INTRO/TITLE/SELECT/PLAY/PAUSE/RESULT transition and six BMP frames
```

导出的 `m2_intro/title/select/play/pause/result.bmp` 仅是临时仿真产物，未纳入仓库。
本测试未覆盖 TF/BMP/SDRAM/HDMI、HDMI 音频、TD 实现/时序或板级下载。
