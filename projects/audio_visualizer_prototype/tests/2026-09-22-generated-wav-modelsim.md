# 生成音频驱动的 RTL 仿真记录

## 输入资产

- 背景图：`assets/living-rhythm-garden-background-v1.png`
- 音频：`assets/sunrise-pulse-48k-mono-v1.wav`
- 音频格式：原创合成的 12 秒、48 kHz、16-bit、单声道 PCM WAV。
- 取样窗口：WAV 头后第 5 秒、偏移 223 个样本处连续 64 个 PCM 样本。

## 验证

`tb_audio_visualizer_wav_frame.v` 以二进制方式读入这一段 WAV，原样送入 `pcm_spectrum_4band`。

ModelSim 输出：

```text
PASS real WAV frame: levels=255,188,61,2
PASS: real 48 kHz WAV frequency-frame RTL check Errors: 0
```

对应预览图 `assets/sunrise-pulse-spectrum-preview-v3-rtl-levels.png` 的四根柱高度按上述 RTL 实测等级线性换算，不是手绘或由另一套音频分析器替代。

## 边界

这是纯 RTL 与离线视觉预览验证，不包含 TD 综合、HDMI 实际输出、TF/BMP/SDRAM 主链路或板测。
