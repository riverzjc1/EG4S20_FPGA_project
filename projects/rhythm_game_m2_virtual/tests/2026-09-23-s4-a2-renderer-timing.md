# A2 音符坐标算术改写与时序复验（2026-09-23）

## 结论

`rhythm_renderer.v` 的默认参数（`JUDGE_Y=198`、`APPROACH_MS=1200`）改用精确的定点倒数求音符纵坐标，移除了像素组合路径上的有符号除法。差分测试对旧实现逐点比较 39,033 次，颜色输出一致；非默认参数仍使用原算式。

TD routed 后，25 MHz 像素时钟组 setup WNS 从读 FIFO 修复版的 **−20.854 ns** 变为 **+1.166 ns**，该项达标。全设计 setup WNS 仍为 **−6.699 ns**，来自未改动的 125 MHz SDRAM 时钟组；因此尚未完成全设计时序验收，也没有可下载或板测产物。

| TD 报告口径 | LUT | 寄存器 | BRAM9K | DSP | setup WNS |
|---|---:|---:|---:|---:|---:|
| A2 gate | 7,731 | 3,595 | 18 | 22 | −5.291 ns |
| A2 routed | 7,837 | 3,684 | 18 | 22 | −6.699 ns |

旧 FIFO 修复版 gate 为 9,520 LUT、3,595 寄存器、18 BRAM9K、14 DSP；旧 routed 全设计 WNS 为 −20.854 ns。新 gate LUT 减少 1,789，DSP 增加 8；两个阶段的资源数字不可混用。读 FIFO 实例仍为 **57 LUT、94 寄存器、2 BRAM**。新增 `check_ram_inference.ps1` 在 TD gate 后运行，确认 BRAM 叶子合计 18、无 `SYN-5042` 和展开的存储器。

## 实际执行的回归

| 范围 | 结果 | 原始运行目录 |
|---|---|---|
| A2 新旧渲染器差分，含默认和非默认参数 | PASS，39,033 次颜色比较 | `E:\FPGA_Sim\a2_renderer_accept_20260923_1` |
| S2 真实 SDRAM 帧缓存 | PASS，3 次 BMP 写入、8 帧、2,457,600 个核对像素 | `E:\FPGA_Sim\a2_s2_20260923_01` |
| S3 真实 SDRAM＋OSD | PASS，387,072 个背景点、4 个判定点、32 个频谱点 | `E:\FPGA_Sim\a2_s3_20260923_01` |
| S4 场景生命周期集成 | PASS，INTRO/TITLE/SELECT/PLAY/PAUSE/RESULT/restart | `E:\FPGA_Sim\a2_s4_lifecycle_20260923_01` |
| TD 综合、布局布线、routed STA、BRAM 映射检查 | 实现完成；像素组达标，整体时序仍开放 | `E:\FPGA_Sim\a2_timing_20260923_01` |

S4 真实 SPI 整机长测曾在 `E:\FPGA_Sim\a2_s4_20260923_01` 启动，随后按用户要求中止；**没有 PASS 结果，不属于本次验收**。中止时的日志、源码清单及 `INTERRUPTED_BY_USER` 状态也已归档，便于核对这项边界。该链路在读 FIFO 修复版已经完整通过。本次 A2 只改渲染器算术，使用差分、S3 OSD 和 S4 场景集成覆盖相关功能；若后来改动 SPI、缓存或 HDMI 链路，仍须重新运行整机长测。

## 证据与重跑

[独立 A2 证据集](s4-a2-evidence/evidence-sha256.csv) 包含日志、TD area/timing/flow 报告、BRAM 检查输出、每次运行的源码哈希清单、旧渲染器基线副本和基线提交号。旧 `s4-evidence/` 与 `s4-fifo-bram-evidence/` 均未改写。新 TD 输入清单相对 FIFO 修复版新增了 `check_ram_inference.ps1`；A2 差分运行清单明确包括 `tb_rhythm_renderer_a2.sv`。

从仓库根目录运行 `& .\projects\rhythm_game_m2_virtual\scripts\audit_s4_a2_results.ps1` 可核对归档文件哈希、必需 PASS 标记、routed 报告、像素时钟 WNS，以及当前运行输入哈希。退出码 0 表示归档完好且当前输入与 A2 运行一致；2 表示归档完好但当前输入已偏离；证据损坏或关键断言失败会报错。核收不会重新仿真或关闭整体时序。

重跑入口依次为 `run_renderer_a2.ps1`、`run_sdram_framebuffer.ps1`（无参数和 `-GameOverlay`）、`run_s4_validation.ps1 -Cases lifecycle`、`run_s4_timing.ps1`；每次指定新的纯英文 `-RunRoot`。TD 与 ModelSim 重活应串行执行。
