# HX4S20 官方例程验证记录

> **历史记录，2026-09-22 更正**：下文保留 9 月 21 日实际失败过程，不能当作当前状态。最新 [媒体验证报告](../../rhythm_game_m2_virtual/tests/2026-09-22-media-validation.md) 已记录 TD 6.2 完成综合/实现/bitgen，但 Setup WNS=-6.699 ns，时序未闭合；“当前许可证阻塞”已过期。“不采用 TF/BMP/SDRAM”的旧取舍也已被选题一基础要求覆盖。此处不重写原始实验结论，以便追溯。

## 结论

`lab_ex5_i2s` 值得作为本项目的**接口与模块参考**，但不能原样作为音游工程的基础，也不能在当前电脑上完成 TD 的综合、布局布线与比特流生成。

- 可复用方向：HDMI 1.4b 加密发射核、`video_rgb_to_axis_640x480` 的视频流接口、HDMI 音频的 PCM/ACR 接口约定。
- 不应复用：TF→BMP→SDRAM 双帧缓存数据通路。音游 MVP 应采用逐行实时渲染，不需要它。
- 当前阻塞：TD 6.2.168116 在 `optimize_rtl` 前报告 `RUN-8008 ERROR: License expired!`。下载驱动/板卡不参与这个问题。

## 定位与工具

- 原始资料：`E:\BaiduNetdiskDownload\HX4S20_Contest_202606 _v1`
- 纯英文解压验证副本：`E:\FPGA_Sim\hx4s20_official_2026\lab_ex5_i2s`
- TD：`E:\Anlogic\TD_6.2.1_Engineer_6.2.168.116`
- 仿真器：ModelSim SE-64 10.4

官方 `lab_ex5_i2s` 工程器件为 `EG4S20BG256`；顶层为 `top`，使用 50 MHz 输入、640×480 视频、48 kHz HDMI 音频。

## TD 编译尝试

用 `td_commands_prompt.exe` 从 `...Runs\syn_1` 目录执行 TD 自带 `DefaultFlow.tcl`。

结果：

1. 成功载入 EG4S20BG256、项目、34 个源文件、IP 约束、ADC/SDC 约束，并完成顶层 `top` elaboration。
2. 进入 RTL 优化前停止，唯一阻断错误为过期许可证：`RUN-8008 ERROR: License expired!`。
3. 因此没有把“已有压缩包中的旧 Run 结果”当作本机本次综合、P&R 或 bitstream 的证据。

## ModelSim 结果

### 官方普通 HDMI 彩条工程

`DEMO/31_hdmi_tx_display_A` 的原始 `sim_do/sim.do` 无法直接使用：

- 绝对路径指向原作者电脑；
- testbench 实例化 `hdmi_display`，而源码实际模块名为 `hdmi_tx_display`；
- 修正 testbench 后，完整加密 TMDS 发射核因顶层存在未连接端口而在约 0.77 us 持续产生 X 值迭代，未能推进到一帧。

这说明该工程可用于查看 HDMI 原语和接口，但目前不能作为“通过全系统仿真”的基线。

### 可执行回归

仓库中的两个 testbench 均直接引用官方未修改 RTL：

| 验证项 | 时长 | 结果 |
|---|---:|---|
| `vga_disp` 开源像素时序 | 35 ms | PASS，HS 边沿 2186、VS 边沿 4 |
| `hdmi_audio_tone_i2s_64fs` → `I2S_receiver` → `audio_arc_calculate` | 3 ms | PASS，PCM 样本 143、ACR 更新 2、最后 N=6144 |

相关测试文件：

- `src/sim/tb_vga_disp.v`
- `src/sim/tb_audio_chain.v`
- `src/sim/tb_hdmi_tx_display.v`：保留作完整链路复测入口；当前受上列官方顶层/加密核仿真缺陷阻塞。

## 发现的参考工程风险

1. `vga_disp.v` 的计数边界为 `hcnt < 800` 和 `vcnt < 525`，实际总周期为 801×526。以 25 MHz 计算，帧率约 59.336 Hz，不是严格的 640×480@60 标准时序（800×525 时约 59.524 Hz）。
2. `lab_ex5_i2s` 不含全工程 testbench；只有异步 FIFO 的仿真模型，不能把其“有 bit 文件”当作仿真已通过。
3. HDMI 发射核源码经加密，适合稳定复用接口；游戏自研逻辑不要耦合其内部实现。

## 对音游 MVP 的采用边界

采用：官方 HDMI_B 管脚/SDC、HDMI 发射核外围接口、RGB→AXI-Stream 桥、48 kHz PCM→ACR→HDMI 音频接口。

不采用：TF/BMP 扫描、SDRAM 帧缓存、双缓冲图片轮播、示例中的彩条顶层。

下一步：安装或更新合法且未过期的 TD 许可证后，重新执行 `lab_ex5_i2s` 的 SYN→PHY→bitgen；随后以官方 HDMI 核为黑盒，先为音游的 `video_timing + renderer + RGB/AXIS` 建立独立 testbench。
