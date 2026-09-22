# SDRAM 真控制器仿真与时序诊断｜2026-09-22

## 结论

> 同日后续S2长负载发现原自动刷新模式偶发相邻REF仅8ns，本报告的短用例没有触发它。S2通过官方手动刷新接口统一仲裁，并完成完整BMP/帧缓存验证；最新边界见 [S2实测](../../rhythm_game_m2_virtual/tests/2026-09-22-sdram-framebuffer.md)。以下保留S1当时结果。

官方 lab_ex5 的加密 `sdr_as_ram/sdr_init_ref/sdr_wrrd` 已在 ModelSim 10.4 中真实编译、运行，并连接安路 APUG011 附带的未修改 IS42s32200 总线功能模型。**270° 理想相位 + 刷新宏括号修正的候选配置通过完整功能测试；现有生产例程配置仍有已复现失败，TD 时序仍未闭合。**

本次没有改动外部原始官样、生产 PLL 或 SDC，没有重新综合或上板。候选 `global_def.v` 在本工程 `src/hdl/sdram/`，由脚本只覆盖隔离运行副本。不得把此结果写成“原生产工程通过”或“EG4S20 器件时序通过”。

## 一条命令与目录

仓库根 PowerShell：

```powershell
# 10 项媒体分层回归 + 5 组 SDRAM 因果/负例对照
& .\projects\official_example_validation\scripts\run_all_simulations.ps1

# 只跑 SDRAM 对照矩阵
& .\projects\official_example_validation\scripts\run_all_simulations.ps1 -Suite Sdram

# 单跑候选配置；默认参数则复现原始 180° 失败
& .\projects\official_example_validation\scripts\run_sdram_probe.ps1 -PhaseNs 6 -FixRefreshMacro
```

源码留在仓库 `projects/`，文档入口留在 `docs/`，每次仿真自动建立 `E:\FPGA_Sim\regression_<时间戳>`。拒绝覆盖旧目录。每个 SDRAM case 保存配置 JSON、输入 SHA256 和完整日志。`.do` 使用 `onerror/onbreak` 及返回码，不能靠进程“跑完”判成功。

最新统一运行：`E:\FPGA_Sim\regression_20260922_153949`。仓库精简证据位于同目录下的 [sdram-validation-evidence](sdram-validation-evidence/)。完整波形/运行副本不进入 Git。

该入口已实际跑完：原有 10 项媒体分层测试全部 PASS；`m1_snapshot_integration` 与 `virtual_top` 仍各有 5 条既有缺端口告警，未在此次 SDRAM 工作中修复。逐项结果、日志路径和 SHA256 见 `sdram-validation-evidence/media-regression-summary.csv`。

## 五组对照

| 用例 | SDR 时钟相对应用时钟 | 刷新宏 | 实际结果 |
|---|---|---|---|
| original_180 | 延迟 4 ns，180° | 原始 | 第四字读为 `zzzzzzzz`；刷新间隔表达式为 0 |
| phase_only_270 | 延迟 6 ns，270° | 原始 | 四字读回通过，但没有自动刷新，检查器报错 |
| macro_only_180 | 延迟 4 ns，180° | 修正 | 第四字仍读为高阻态，说明宏修复没有掩盖读回问题 |
| candidate_270 | 延迟 6 ns，270° | 修正 | 全套读写/掩码/刷新/复位检查 PASS |
| checker_negative | 延迟 6 ns，270° | 修正 | 人为翻转预期数据的一位，立即报读回错误，证明比较器生效 |

矩阵中的 `EXPECTED_FAILURE` 表示按预期复现缺陷或负例，不是该配置功能通过。候选配置共提交 **8392 个写字、逐字校验 8340 个读字，观察到 10 次刷新、4183 次 ACT、2085 次 READ、2098 次 WRITE**。

覆盖：

- 初始化完成、PRECHARGE ALL、模式字 `0x032`（顺序突发 4、CL=3）。
- 四个 Bank、列/Bank 与行边界、最终字地址 `0x1fffff`；不同地址写完后反向回读，检查地址别名。
- 16 种字节掩码，包括完全屏蔽写；空闲时把写掩码恢复为 0，避免 DQM 屏蔽后续读数据。
- 8192 字连续写/读（各 65.536 μs），跨越刷新计时间隔；传输结束后必须观察到刷新，随后再次比较数据。
- 空闲自动刷新后的保持、控制器复位后重新初始化再读写。
- 数据比较使用四态不等，X/Z 不能混作 PASS；设置总超时，意外/多余读响应直接失败。

## 已定位的两个问题

### 1. 刷新宏展开为 0

外部官样 `include/global_def.v` 原式：

```verilog
`define SDR_CLK_PERIOD 1000000000/125000000
`define SELF_REFRESH_INTERVAL 64000000/`SDR_CLK_PERIOD/2**(`ROW_WIDTH)
```

宏是文本替换，得到左结合的整数除法 `64000000/1000000000/125000000/2048`，结果为 **0**。`init_cnt == SELF_REFRESH_INTERVAL - 10` 无法触发正常刷新请求。日志直接输出该表达式的实际求值，而不是只凭阅读推测。

候选修复为两个宏均加括号，得到 **3906 个周期**，约 **31.248 μs**；实测刷新命令恢复。数据仍由未修改的控制器和存储模型处理。

### 2. 理想 180° 相位下的读窗口不匹配

原配置第一次四字读取：第三字返回后，DQ 上确实出现过正确第四字 `65cace73`，但模型在控制器有效读响应对应采样前已释放总线，返回 `zzzzzzzz`。原始 trace 保留在 `original_180` 日志。

参考模型保持默认 `tAC=5.5 ns`、`tOH=2.5 ns`。270° 单变量对照修复该模型下的突发读回，单独改刷新宏不修复它。**这个结果只确定了控制器/参考模型/理想时钟之间的采样问题，不能直接推出生产 PLL 改 270° 就会通过 STA 或上板。** 模型的真实芯片匹配与硬件时钟网络延迟仍需验证。

## TD 最差路径解释（本次只读原报告）

来源：`E:\FPGA_Sim\media_validation_20260922\official_td\src\td_project\HDMI1.4b_Transmitter_v1.0_Runs\phy_1\HDMI1.4b_Transmitter_v1.0_pr.timing`。

| 项目 | 报告值/含义 |
|---|---|
| 发起 | `U3/sdram.dq[0]`，PLL `clkc[2]`，125 MHz，4 ns 上升沿 |
| 捕获 | `U3/sdram_syn_1.bpad`，`ext_mem_clk`，125 MHz，8 ns 上升沿 |
| 理想预算 | 4.000 ns，半周期 |
| 数据路径 | 6.453 ns = hard IP 5.000 + PAD 寄存器 1.453；没有 LUT 逻辑层 |
| 报告时钟偏斜 | 4.306 ns；发起/捕获网络不平衡进一步损失裕量 |
| Arrival / Required | 18.272 / 11.573 ns |
| Slack | 11.573 − 18.272 = **−6.699 ns** |
| 同组影响 | 32 个 DQ 端点，TNS −214.368 ns；总 TNS −293.216 ns，仍有其他违例 |

当前明确的是：半周期预算、hard-IP/PAD 延迟、时钟网络偏斜共同造成这组负裕量，不是多层游戏组合逻辑所致。不能靠改刷新宏、把读路径设成 false path、或者把关联时钟声明异步来宣称收敛。后续在隔离 TD 副本验证时钟/采样方案，并保留全量前后 STA；本次没有对此作未验证修改。

另外，原 SDC 将同时工作的 `video_clk` 与 `hdmi_5x_clk` 标为 exclusive；需结合实际序列化路径审查该例外，不能把现有覆盖率直接当成完整分析。

## 模型来源与证据边界

- TD 安装目录的 `eg_phy_sdram_2m_32.v` 不能作为有存储行为的模型。本次使用比赛资料 ZIP 内的 `APUG011_high_performance_sdram_read_write_reference_design_v1.2.zip/source_code/model/IS42s32200.v`。
- 模型自身声明为 **IS42s32200 -7 BUS Functional，v1.1，2004-08-10**；安路 APUG011 v1.2（2023-06）随参考工程提供。地址结构为 4 Bank × 2048 行 × 256 列 × 32 bit。
- 原始模型 SHA256：`6aad09c411b00e319ea6e7ff5a85453eb990532541ae368084406f78a276690b`。`prepare_sdram_model.ps1` 可从本机原 ZIP 精确提取并校验；不从网络随意下载模型。
- 未修改模型时序参数，未使用 `+notimingchecks`。运行脚本拒绝模型 ERROR、时序 violation 和非白名单告警。官方加密 RTL 的 unsized concatenation 需 `vlog -permissive`；保留 1 条编译、4 条优化 `2121` 告警，不对其作隐藏。
- 观察到初始化 PRECHARGE ALL→MRS、初始化阶段 REFRESH 次数为 0。模型不强制检查上电前置刷新次数，也不模拟真实电容数据衰减；本次不能证明初始化满足实际 SiP 数据手册、温压角或长期保持要求。
- 功能仿真无 PLL 抖动、布线/封装延迟和 SDF，未做上板。生产整机、HDMI 接收端、显示 FIFO 欠读、音画同步均另行验收。

## 下一步

先将候选宏纳入隔离 TD 工程，核实真实 SDRAM/IO 采样约束并比较完整 STA；在保留该风险的同时继续 S2 的有限停顿、帧完成与帧边界切换测试。S3 音符消除快照、S4 整机 HDMI/音频仍在 [仿真路线](../../../docs/仿真推进路线_2026-09-22.md)，本报告不将其列为完成。
