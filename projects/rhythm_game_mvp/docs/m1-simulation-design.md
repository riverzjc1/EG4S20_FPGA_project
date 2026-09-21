# M1 最小音游原型：无板卡可视/可听仿真设计

## 范围与验收

这是当前 M1 的**纯 RTL 最小切片**，用来验证“固定谱面 → 判定 → 动态交互画面 → 节拍音”的基本体验。当前视觉原型采用四轨下落式呈现，仅作为一种可替换的玩法实现；它不是 HDMI 顶层、也不替代后续 50 MHz/像素时钟跨域设计。

- 分辨率：仿真专用 320×240（最终默认显示档仍以官方例程实测为准）。
- 谱面：四个 ROM 音符：`{1000, lane0}`、`{1500, lane1}`、`{2000, lane2}`、`{2500, lane3}`，单位为 ms。
- 判定窗：PERFECT ±25 ms、GOOD ±75 ms、超过 +75 ms 自动 MISS。
- 图像验收：在游戏时间 1400 ms 导出 PPM；应能看见第 2、3、4 轨的下落音符和判定线。
- 音频验收：导出 1 s / 8 kHz / 单声道 / 8 bit PCM WAV；为四段方波音符，仅用于确认 FPGA 侧 PCM 数据流可被听取，不作为 F14 最终音色。
- 判定验收：仿真注入 PERFECT ×2、GOOD ×1、漏按 ×1，断言 P/G/M=`2/1/1`，最大连击为 3。

## 模块与端口

```
rhythm_game_core (游戏时钟域)
  clk, rst_n, key_rise[3:0] -> game_time_ms, perfect/good/miss/max_combo

rhythm_renderer (像素组合逻辑模型)
  pixel_x, pixel_y, game_time_ms, combo -> red/green/blue

rhythm_audio_demo (音频采样时钟模型)
  clk, rst_n -> pcm_u8
```

`key_rise` 是已经完成消抖和边沿检测后的事件总线；本切片内只有单一仿真时钟，因此没有 CDC。正式工程会以游戏状态快照双缓冲把游戏域数据送往像素域。

## 运行方式

仓库路径含中文，不能直接供 ModelSim 使用。将 `projects/rhythm_game_mvp/src` 临时复制到纯英文目录（例如 `E:\FPGA_Sim\rhythm_game_mvp\src`）后执行 `run.do`。仿真生成 `artifacts/rhythm_frame_1400ms.ppm`、可直接预览的 `rhythm_frame_1400ms.bmp`，以及 `rhythm_demo.wav`。
