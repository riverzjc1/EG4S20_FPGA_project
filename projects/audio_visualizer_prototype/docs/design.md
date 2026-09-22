# 音频可视化最小验证设计

## 目标与边界

验证“同一份将送入 HDMI 音频发送器的 PCM 数据”可以驱动画面上的频段柱状图。原型只覆盖算法和 OSD，不替代官方 TF/BMP/SDRAM/HDMI/固化基础链路。

不从 HDMI 物理输出回采音频。PCM 抽头必须位于 HDMI 音频编码前。

## 模块树

```text
HDMI 音频 PCM 发生/回放模块
  └─ pcm_sample[15:0], sample_valid (48 kHz)
       └─ pcm_spectrum_4band (50 MHz 游戏/分析域)
            └─ level_0..3[7:0], frame_valid
                 └─ spectrum_overlay_4band (像素域)
                      └─ overlay_en, overlay_rgb565
```

正式接入时，若 PCM 产生与分析不在同一时钟域，`pcm_sample/sample_valid` 前增加异步 FIFO；`level_0..3` 从分析域到像素域采用帧边界快照双缓冲。

## 端口定义

| 模块 | 输入 | 输出 | 说明 |
|---|---|---|---|
| `pcm_spectrum_4band` | `clk`、`rst_n`、`pcm_sample[15:0]`、`sample_valid` | `level_0..3[7:0]`、`frame_valid` | 64 个有效 PCM 样本形成一帧。|
| `spectrum_overlay_4band` | `de`、`pixel_x/y`、四个 `level` | `overlay_en`、`overlay_rgb565` | 640×480 下在底部绘制四条柱。|

## 固定点与资源预期

- 采样率：48 kHz；帧长：64；频段：FFT bin 1/2/4/8，即 750 Hz/1.5 kHz/3 kHz/6 kHz。
- 系数为 Q1.14 的 `2*cos(2πk/64)`；每个频段一个 16×36 位乘法器，综合时应映射到 DSP。
- 幅值采用 `abs(s[n]) + abs(s[n-1])` 的近似并饱和到 8 bit；这是视觉显示而非音频测量仪。
- 正式资源门槛：仅当 TD 报告显示全工程 LUT 小于 12K、DSP/ERAM 余量充足且 WNS/TNS 均满足时，才继续扩展频段数量或替换为 FFT。

## 验收

仿真分别输入 1.5 kHz 与 3 kHz 的 64 点正弦帧。对应频段必须严格高于其余三个频段；随后检查代表柱内部像素输出已被 OSD 覆盖。
