# S4 电脑端硬件实现与时序核验

**验收结论：不通过。** 当前 S4 数据通路的诊断封装能够编译和综合，但布局打包超过 EG4S20 容量，未进入布线；没有本版本的 routed STA 或可下载产物。用户明确板卡尚未到手，板测记为等待实物。

本结论与 S4 七项功能仿真独立重跑通过并不矛盾：RTL 行为正确不能证明能够映射到目标器件并满足时序。

## 运行与边界

- TD 6.2.168116，器件 EG4S20BG256，默认速度等级 NA。
- 原始 S4 实现诊断目录：`E:\FPGA_Sim\s4_timing_20260922_181555`。
- 顶层 `m2v_sta_top` 仅连接原 `m2v_system_top`、官方两组 PLL 与 `EG_PHY_SDRAM_2M_32`。ModelSim 已完成新封装编译/绑定，不将空行为硬件原语冒充 SDRAM 功能模型。
- S4 功能 RTL 未修改。36 项运行输入哈希与当前文件一致；原 S4 核收仍为 `cases=23 files=34 sources=62` PASS。
- 采用 50 MHz 游戏、100 MHz SD、125 MHz 内存、25 MHz 像素、125 MHz 串行；内存相移保留官方 180°。未将功能仿真 270° 候选直接写进生产 PLL。
- 使用真实 PLL 推导时钟，未沿用旧 `video_clk/hdmi_5x_clk` 互斥例外，未新增全域 false path。命令/状态仍为诊断端口，未做板级引脚分配或完整外部 I/O/CDC 物理时序约束。因此本封装的 STA coverage 不等于板级验收覆盖率。
- 脚本检测到缺失最终 routed 报告后明确报失败；TD 本身错误退出时仍可能返回进程码 0，不能只看该返回码。

## 实测阻断项

| 检查项 | 原始 S4 诊断结果 |
|---|---|
| LUT（TD Utilization Statistics 口径） | 18349 / 19600，93.62%，超过项目 <12K 护栏 |
| 寄存器 | 15931 / 19600，81.28% |
| BRAM9K / DSP / PLL | 16 / 14 / 2 |
| 综合阶段 setup WNS / TNS | −29.340 / −4960.289 ns |
| 综合阶段 hold WNS / TNS | +0.471 / 0 ns；不是 routed hold 验收 |
| 综合阶段 STA coverage | 99.70%；外部 I/O 与诊断接口仍不完整 |
| 布局打包 | `PHY-9009 ERROR: Design's mslice number = 5758, exceeds the limit 4900` |
| 布线 / 最终 STA / bitstream | 未执行 / 无报告 / 未生成 |

### 1. 读 FIFO 未映射 BRAM

TD 报 `SYN-5042 Failed to infer ... core/framebuffer/u_read_fifo/... as BRAM`。层次资源报告显示读 FIFO 占 8854 LUT、12406 个 seq、0 BRAM；其 RAM 子模块占 8802 LUT、12312 个 seq。不是整个系统本来就需要如此多片内存储逻辑。

进行了隔离单变量综合对照：只将复制出来的 `m2v_sdram_framebuffer.v` 中读 FIFO 参数 `SHOW_AHEAD_EN` 从 1 改为 0，其他 HDL 文件哈希相同。目录 `E:\FPGA_Sim\s4_timing_fifo_default_20260922_1820`；只综合，没有布局布线或功能验收。

| 资源 | 原始 show-ahead=1 | 对照 show-ahead=0 |
|---|---:|---:|
| LUT | 18349 | 9531 |
| 寄存器 | 15931 | 3619 |
| BRAM9K | 16 | 18 |
| DSP | 14 | 14 |

该对照确认此配置在当前 TD/IP 组合下触发了 BRAM 推断问题。**不能直接把参数改回 0 当成修复**：S4 的像素数据/有效信号对齐依赖原 show-ahead 语义。正式修复应采用可映射 BRAM 的读取模式及匹配的预取/有效流水线，再回归 S2/S3/S4。

### 修复验收更新（2026-09-23）

已将功能 RTL 改为 IP 默认 `SHOW_AHEAD_EN=0` 的同步读模式，并移除背景像素路径中原 show-ahead 专用的额外数据寄存。`pixel_valid` 保持原 `DE` 节拍；最后一个有效字不再以更新后的 FIFO `empty` 作数据门控。S2 真实 SDRAM 帧缓存和 S3 真实 SDRAM+OSD 回归通过。

新的 TD 运行目录 `E:\FPGA_Sim\s4_timing_fifo_bram_20260922_234924` 的综合报告为 9520 LUT、3595 个寄存器、18 个 BRAM9K；`u_read_fifo` 为 57 LUT、94 个寄存器、2 BRAM。已通过 placement 和 routing，原 MSlice 容量阻断消失。最终 routed STA 为 setup WNS −20.854 ns、TNS −782.043 ns、hold WNS +0.004 ns；最差路径仍是第二项所述的像素域 `visible_bundle` 至 HDMI AXIS 数据寄存器。详见 [读 FIFO 修复记录](2026-09-22-s4-read-fifo-bram-fix.md)。

修复后的 `td-gate.area`、`td-routed.area`、`td-routed.timing`、`td-flow.status` 和运行源码清单已另存于 [s4-fifo-bram-evidence](s4-fifo-bram-evidence/evidence-sha256.csv)；下文 `s4-timing-evidence/` 继续记录修复前的失败基线，未被覆盖。

### 2. 像素域组合路径过长

综合最差路径从 `core/scene/u_snapshot/visible_bundle_reg[80]` 到 `core/hdmi/axis/data_reg[2]`，预算 40 ns，数据延迟 69.224 ns、61 层逻辑（含 40 ADDER、1 MULT18）。报告路径经过 `rhythm_renderer.v:41` 的第四音符纵坐标计算，即乘法、带符号除法与绘制判定串联。

该路径为同一像素域内部路径，不能通过将 HDMI 像素/串行时钟设为互斥或对 SDRAM 调相来修复。需将每帧/每毫秒的音符位置预计算，或流水化相关算术，并保持快照及视频对齐；修改后重新功能回归和 STA。此处是修复方向，尚未实施。

### 3. 时钟/板级约束仍需完成

旧媒体基线 WNS=−6.699 ns 仍未收敛。此处 −29.340 ns 是新 S4 诊断封装的综合估计，二者不是同一顶层/约束/实现阶段，不能作直接性能前后比较。

新实现仍需核实内存 PLL/采样窗口、Gray 指针最大延迟及握手保持总线的物理约束，补齐真实板级接口、引脚和外部时序。综合还出现加密 SDRAM 源的 undriven clock 等告警，旧基线也有相同类别；未经后映射路径核查，既不认定为新 RTL 断线，也不直接忽略。

## 留档与重跑

证据在 [s4-timing-evidence](s4-timing-evidence/td-console.log)：完整 TD 日志、ModelSim 绑定日志、原始工程/TCL/SDC、综合资源/时序报告、原始输入清单和单变量对照报告。所有失败尝试保留在英文运行目录。证据哈希见 [evidence-sha256.csv](s4-timing-evidence/evidence-sha256.csv)。

```powershell
# 原始当前 S4 诊断；当前预计在容量检查处失败，不表示时序通过
& .\projects\rhythm_game_m2_virtual\scripts\run_s4_timing.ps1
```

对照可在新的英文目录复制原运行的 `user_source` 和 `td_project` 工程/TCL，仅修改上述参数，在 `td_project` 工作目录执行归档的 `fifo-default-probe.tcl`；此对照改变读取语义，不可下载或替代 S4 源码。

下一步顺序：读 FIFO 的 BRAM 映射及像素流水线 → 音符坐标关键路径 → 板级时钟/约束与完整布局布线 → 再验收 STA；板卡到手后才能进行下载、实际显示/出声与固化验收。本轮未修改已验收功能 RTL，未 commit/push。
