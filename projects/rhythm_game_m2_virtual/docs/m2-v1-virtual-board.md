# M2-V1 虚拟板级闭环：TF/BMP、双帧缓存与显示器

## 目标与边界

本切片在 ModelSim 中验证选题一基础显示链路的**功能语义**：两张真实的
640×480、24-bit BMP 被当作 TF 卡内容载入两份行为级帧缓存，显示端按像素地址
读取当前缓冲，手动和自动事件翻转显示缓冲，并导出 BMP 供视觉检查。

它不是 SD 卡 SPI 协议、外部 SDRAM 电气时序、HDMI TMDS PHY 或固化启动仿真。
这些测试模型含 `$fopen`、层级内存预装载，不能综合，也绝不进入 bitstream。

## 模块树

```text
tb_m2v_framebuffer
  ├─ 虚拟 TF/BMP DMA（testbench task，读取真实 BMP）
  ├─ m2v_framebuffer（两份 640×480×RGB888 行为级 SDRAM）
  ├─ m2v_frame_switcher（手动/自动显示缓冲选择）
  └─ 虚拟显示器（testbench raster sink，导出 BMP）
```

后续 M2-V2 会在 `m2v_framebuffer` 的像素读口与虚拟显示器之间加入游戏 OSD；
实际顶层则以官方 TF、SDRAM、视频时序和 HDMI IP 替换 testbench 两端，M1/M2
游戏业务逻辑保持不变。

## M2-V2：已完成的 OSD 接入

`m2v_ui_compositor` 已把 `rhythm_m2_ui_renderer` 映射为 2 倍像素大小的 640×480
OSD，输入仍然来自 `m2v_framebuffer`。它只在入场卡片、标题卡片、曲目卡片、
轨道/HUD、暂停卡片及结算卡片区域覆盖背景；其余坐标原样透传 BMP 像素。

这证明“TF/BMP/SDRAM 是主画面，游戏是交互 OSD 扩展”的显示组合可运行，但不等价
于像素时钟 CDC 或 HDMI 上板验证。

## M2-V3：已完成的 48 kHz PCM 业务接口

`m2v_pcm_sequence` 从 50 MHz 游戏时钟以分数分频生成 48 kHz 的
`sample_valid + signed 24-bit L/R PCM` 接口。它是将来接入官方 I2S/ACR/HDMI
音频模块的上游，而非自建 HDMI 音频物理层。testbench 将该流收集为标准 16-bit
stereo WAV，以便确认采样率、数据格式和基本声音内容。

## 接口与验收

| 模块 | 接口 | 作用 |
|---|---|---|
| `m2v_framebuffer` | `pixel_addr[18:0]`、`display_buffer` → `pixel_rgb` | 行为级 ping-pong 帧缓存读口。 |
| `m2v_frame_switcher` | `manual_next`、`auto_enable`、`auto_tick` → `display_buffer` | 已完成帧之间的显示缓冲选择。 |

testbench 从 `assets/card_image_0.bmp`、`card_image_1.bmp` 读取图片，断言两帧签名不同，
并依次导出首图、手动切图、自动切回三张帧图。通过条件是所有断言成功且没有 X 像素。
