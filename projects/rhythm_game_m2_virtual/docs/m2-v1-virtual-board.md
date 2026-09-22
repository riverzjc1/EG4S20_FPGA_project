# M2-V1 虚拟板级闭环：TF/BMP、双帧缓存与显示器

最新分层验证见 [M2-V6 媒体验证报告](../tests/2026-09-22-media-validation.md)：
新增例程 SPI 引脚级测试、BMP RTL 逐像素核验、640×480/720p 扫描及音频回归。
TD 媒体基线已重新生成 bitstream，但最终时序未闭合；真实 SDRAM 器件时序尚未仿真。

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

## M2-V4：已完成的游戏域到像素域快照 CDC

`m2v_ui_snapshot` 使用像素域请求 toggle、游戏域应答 toggle 与稳定数据保持寄存器，
在帧边界将 `ui_state`、曲目、时间、P/G/M 和连击作为同一份快照传给像素域。它避免把
M1/M2 游戏寄存器直接跨时钟连到渲染器；下一步顶层只需把请求脉冲绑定到视频帧起始。

## M2-V5：已完成的虚拟功能顶层

`m2v_virtual_top` 已把 M2 UI 控制器、M1 判定核心、PCM 音序、双帧缓存、CDC 快照和
OSD 合成器连接起来。其接口边界是 `pixel_x/y → pixel_rgb` 与 `sample_valid + PCM`；
后续官方顶层在这些边界外连接真实 TF/SDRAM、视频时序和 HDMI 音频 IP。

`rhythm_game_core` 和 `m2v_pcm_sequence` 新增 `enable`：只有 `PLAY` 计时并输出音频，
`PAUSE` 冻结两者，`SELECT` 重置下一局的 M1 状态。默认参数仍为 50 MHz；生命周期
testbench 使用加速参数，48 kHz 精确时序由 M2-V3 独立回归。

## 接口与验收

| 模块 | 接口 | 作用 |
|---|---|---|
| `m2v_framebuffer` | `pixel_addr[18:0]`、`display_buffer` → `pixel_rgb` | 行为级 ping-pong 帧缓存读口。 |
| `m2v_frame_switcher` | `manual_next`、`auto_enable`、`auto_tick` → `display_buffer` | 已完成帧之间的显示缓冲选择。 |

testbench 从 `assets/card_image_0.bmp`、`card_image_1.bmp` 读取图片，断言两帧签名不同，
并依次导出首图、手动切图、自动切回三张帧图。通过条件是所有断言成功且没有 X 像素。
