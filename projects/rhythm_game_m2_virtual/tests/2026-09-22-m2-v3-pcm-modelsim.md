# M2-V3 48 kHz PCM 音频接口回归（ModelSim）

- 日期：2026-09-22
- 仿真目录：`C:\Users\sanduo\AppData\Local\Temp\rhythm_m2v_pcm_20260922`
- 被测模块：`m2v_pcm_sequence`（50 MHz → 48 kHz、24-bit stereo PCM）

## 结果

ModelSim 编译、仿真均为 `Errors: 0, Warnings: 0`：

```text
PASS: M2-V3 PCM stream, 480 stereo frames at 48 kHz
```

testbench 采集 480 个采样帧，导出 `m2v_pcm_48k_stereo.wav`。文件大小为 1,964 bytes
（44-byte WAV header + 480 × 4-byte 16-bit stereo PCM），即 10 ms 的 48 kHz 音频。

已断言：相邻 `sample_valid` 的间隔只能为 1041 或 1042 个 50 MHz 时钟；左右声道相同；
波形出现正、负两种有效振幅。

本测试没有经过官方 I2S 接收器、ACR 或加密 HDMI 发射核，不能作为 HDMI 出声的板级结论。
