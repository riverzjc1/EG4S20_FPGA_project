# M2-V2 虚拟 BMP 背景与 UI OSD 回归（ModelSim）

- 日期：2026-09-22
- 仿真目录：`C:\Users\sanduo\AppData\Local\Temp\rhythm_m2v_ui_overlay_20260922`
- 组合模块：`m2v_framebuffer` + `m2v_ui_compositor` + 已验证的 `rhythm_m2_ui_renderer`

## 结果

ModelSim 编译、仿真均为 `Errors: 0, Warnings: 0`：

```text
PASS: M2-V2 virtual SDRAM BMP background with M2 title/select/play/pause/result OSD
```

testbench 从虚拟 TF BMP（草莓）预装载背景缓存，并导出 TITLE、SELECT、PLAY、PAUSE、
RESULT 五张 640×480 合成帧。它断言：

- OSD 外的背景采样点与 SDRAM 像素完全一致；
- 标题、选曲和游玩轨道区域确实覆盖背景；
- 合成输出无 X 像素。

这次验证未包含 M1 判定逻辑的运行时驱动、像素域状态快照、TF SPI/FAT、SDRAM IP、HDMI
TMDS 或音频；它们是后续 M2-V3/V4 与板级集成的边界。
