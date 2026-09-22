# S4 读 FIFO 的 BRAM 映射修复

## 结论

已修复 `m2v_sdram_framebuffer` 中读 FIFO 因 `SHOW_AHEAD_EN=1` 而未推断为 BRAM 的问题。读 FIFO 改回安路 IP 的默认同步读模式，并将背景像素直接取自 IP 的已寄存读数据，保留原有的 `DE`/像素坐标对齐。

TD 综合实测（`E:\FPGA_Sim\s4_timing_fifo_bram_20260922_234924\td_project\s4_gate.area`）：

| 项目 | 修复前 | 修复后 |
|---|---:|---:|
| LUT | 18,349 | 9,520 |
| 寄存器 | 15,931 | 3,595 |
| BRAM9K | 16 | 18 |
| 读 FIFO | 8,854 LUT、12,406 寄存器、0 BRAM | 57 LUT、94 寄存器、2 BRAM |

修复后的设计已完成布局布线，原 `5758 / 4900 MSlice` 容量阻断不再出现。上表使用综合阶段 `s4_gate.area` 口径；布线后的 `s4_phy.area` 为 9665 LUT、3711 寄存器、18 BRAM9K，不应把两阶段数字混用。

## 变更理由

安路 `rfifo_32_32_512` 在 `SHOW_AHEAD_EN=1` 时将读端 BRAM 使能常开且地址带条件加法，TD 6.2 未将该形式推断为 BRAM。官样 `frame_read_write` 使用默认 `SHOW_AHEAD_EN=0`。同步读模式下，IP 在接收 `re` 的同一像素时钟边沿更新其寄存读数据；模块输出不再额外寄存 `rf_data`，否则画面会右移一个像素。

像素有效标志继续按原 `DE` 节拍寄存；数据选择不能以更新后的 `empty` 作门控，否则每帧最后一个像素会被空标志掩掉。

## 功能回归

| 验收 | 命令 | 结果 |
|---|---|---|
| S2 真实 SDRAM 帧缓存 | `run_sdram_framebuffer.ps1` | 通过：3 次 BMP 写入、8 个完整帧、2,457,600 个逐点核对像素、2,457,600 个读返回 |
| S3 真实 SDRAM + OSD | `run_sdram_framebuffer.ps1 -GameOverlay` | 通过：上述帧缓存核对，以及 387,072 个背景 OSD 点、4 个判定点、32 个频谱点 |
| S4 真实 SPI 整机 | `run_s4_validation.ps1 -Cases system` | 通过：5,406 扇区、3 次载图、45 帧背景、20,275,177 个 HDMI 像素、53,219 个音频样本、27,719,152 组串行符号 |

运行目录分别为 `E:\FPGA_Sim\fifo_bram_s2f_20260922_234629`、`E:\FPGA_Sim\fifo_bram_s3_20260922_234756` 和 `E:\FPGA_Sim\fifo_bram_s4_20260922_235845`。

上述三次功能回归和 TD routed 实现的日志、源码哈希清单、资源及时序报告，已单独归档在 [s4-fifo-bram-evidence](s4-fifo-bram-evidence/evidence-sha256.csv)。运行仓库脚本 `scripts/audit_s4_results.ps1` 可核对这些文件及其当前源码哈希。旧 `s4-evidence/` 的 23 项日志保留原运行内容；仅其明确标为“当前源码快照”的哈希表随本次修复更新，不将旧日志称为修复后的独立重跑。

## 未随本项解决的事项

本修复不处理像素域音符坐标算术关键路径。修复后 routed STA 的 setup WNS 仍为 −20.854 ns；该路径仍须按时序核验报告的第二项另行流水化/预计算后，重新进行 S2/S3/S4 功能回归及 routed STA 验收。
