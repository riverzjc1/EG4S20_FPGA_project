# 音频可视化独立验证原型

这是一个不接入板卡顶层的 ModelSim 验证工程，用于确认多媒体主链路完成后可以从 HDMI 音频发送前的 PCM 抽头生成动态 OSD。

本原型没有复制 `Music-Spectrum` 的 RTL，也没有使用 Xilinx/Vivado IP。

## 已验证的最小链路

`48 kHz signed PCM + sample_valid` → `64 点、4 个固定频段 Goertzel 分析器` → `4 条 640×480 柱状 OSD`。

频段中心为 750 Hz、1.5 kHz、3 kHz、6 kHz。64 点窗在 48 kHz 下每 1.333 ms 更新一次。正式接入像素时钟域时必须通过握手快照等方式一致地跨域传递四个频段；不能因为数值更新较慢就直接采样多位寄存器。该 CDC 集成尚未完成。

## 目录

- `src/hdl/pcm_spectrum_4band.v`：纯 Verilog 固定点频段分析器。
- `src/hdl/spectrum_overlay_4band.v`：不使用帧缓存的 RGB OSD 叠加层。
- `src/sim/tb_audio_visualizer_prototype.v`：向 1.5 kHz 与 3 kHz 输入帧注入 PCM 正弦，检查能量落入正确频段，并检查 OSD 输出。
- `src/sim/run.do`：ModelSim 回归脚本。
- `docs/design.md`：模块树、端口、时钟域与接入边界。

## 非目标

这不是 HDMI/TF/SDRAM 顶层，也不代表 TD 综合、时序或板测完成。后续若资源、时序允许，可将分析器替换为 TD FFT IP；接入点仍保持 `pcm_sample/sample_valid` 不变。
