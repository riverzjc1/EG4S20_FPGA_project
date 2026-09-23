# SDRAM 相位与 routed 时序复核｜2026-09-23

## 结论

A2 的像素时序已收敛；全设计最差路径仍在官方 SDRAM 控制器与片上 SDRAM PHY 之间。对隔离的 TD 工程只改 `sys_pll` 的 SDRAM 移位时钟相位，90°、180°、270° 三次布线均未收敛。两个方向的违例此消彼长，因此继续细扫相位不能单独解决 125 MHz 下的这组路径。未修改仓库中的生产 PLL、控制器、SDC 或功能 RTL。

| 移位时钟相位 | `mem_clk → mem_shifted` WNS | `mem_shifted → mem_clk` WNS | 全设计 SWNS |
| --- | ---: | ---: | ---: |
| 90° | −4.787 ns | −4.699 ns | −4.787 ns |
| 180°（原值） | −2.787 ns | −6.699 ns | −6.699 ns |
| 270° | −0.787 ns | −8.699 ns | −8.699 ns |

三个点中，两个方向的 WNS 之和均为 −9.486 ns。以当前报告的时钟周期和路径模型计算，相位只会转移两侧预算；两侧等裕量时的理论上限约为 −4.743 ns，90° 实跑已接近该值。这是**当前 TD 路径模型与布线结果下**的判断，不等于已验证板上存储器必然失效，也不构成添加 false path 或 multicycle path 的依据。

原始 A2 报告：`E:\FPGA_Sim\a2_timing_20260923_01\td_project\final_timing.rpt`；90° 对照：`E:\FPGA_Sim\a2_timing_phase270_20260923_01\td_project\final_timing.rpt`；270° 对照：`E:\FPGA_Sim\a2_timing_phase270_20260923_02\td_project\final_timing.rpt`。首次对照目录名含 `phase270`，但其实际 PLL 参数为 `CLKC2_CPHASE(1)`，TD 报告的上升沿为 2 ns，即 **90°**；以报告而非目录名判定。

官样 `lab_ex5_i2s` 的已布线报告也给出 SWNS −6.699 ns，且最差为同一 SDRAM DQ 路径：`E:\FPGA_Sim\hx4s20_official_2026\lab_ex5_i2s\src\td_project\HDMI1.4b_Transmitter_v1.0_Runs\phy_1\final_timing.rpt`。这说明当前主设计没有独有地引入该最差路径。

本机保存的安路 APUG011 v1.2 参考设计 `source_code/adcsdc/io.sdc` 只有输入时钟和 PLL 推导，没有针对 SDRAM DQ 的例外。手册第 7 节提醒不同硬件、频率和相位可能让读数据错一拍，要求按实际情况调整；第 2.3.1 节建议连续写入时 SDRAM 时钟高于 64 MHz。这些说明支持继续核对实际采样关系，但没有给出可直接复制到当前设计的时序豁免或保证频率。参考资料位于 `E:\FPGA_Sim\vendor_reference\APUG011_v1_2\doc\APUG011_基于ERAM接口实现的高性能SDRAM读写v1.2.pdf`。

## 后续边界

应先查清 EG4S20 SDRAM PHY 的官方时序约束、控制器读写采样关系和板级频率限制，再决定是否调整时钟频率/接口实现。原 S1 功能模型曾在理想 270° 下通过读回，但本次真实布线中 270° SWNS 更差；不能用功能仿真替代 STA。当前没有全设计时序通过的证据，也没有可下载/板测产物。

### 隔离的 50 MHz 试验（未采用）

另在 `E:\FPGA_Sim\a2_timing_sdram50_20260923_01` 的隔离源副本中，将两路 SDRAM 时钟改为 50 MHz、移位时钟延迟 8 ns。TD routed 报告 `s4_pr.timing` 给出 setup WNS **+0.521 ns**、STNS 0，hold WNS **+0.003 ns**；读 FIFO 仍为 2 BRAM。这个诊断顶层未覆盖板级 I/O 时序，裕量很窄，不能当作可上板配置。

降频还要求同步调整帧缓存刷新计数。隔离 S4 仿真把触发间隔设为 30 μs 时，测得相邻刷新 **31.76 μs**，超过测试台的 31.248 μs 限值，因为到期后还要等当前突发事务完成。26 μs 触发点的整机长测按用户要求中止，**没有 PASS 结论**。仓库生产 PLL、刷新计数和测试台均未改动；此试验只作为后续板级排障备选。

后续又在隔离的 S2 帧缓存测试 `E:\FPGA_Sim\s2_sdram50_candidate_20260923_01` 中使用 50 MHz、8 ns 相位和真实 IS42s32200 模型做短回归：刷新触发点约 26 μs 时相邻 REF 达 **33.72 μs**，20 μs 时仍达 **31.76 μs**，两者均超过 31.248 μs 限值；改到约 10 μs 后不再先报刷新超时，但第一帧读回出现 `pixel mismatch ... got=zzzzzz expected=ffffff`。因此**50 MHz / 8 ns 方案功能失败，不可采用**。这是三个探索性隔离运行，使用了同一临时目录中逐次修改的源码；日志分别为 `framebuffer-50mhz.log`、`framebuffer-50mhz-20us.log`、`framebuffer-50mhz-10us.log`，不作为完整可重放验收集。不得把先前的 +0.521 ns STA 结果写成可上板修复。

额外将隔离功能模型的相位改为 7 ns、维持 10 μs 刷新触发，仍在首帧同一位置得到 `zzzzzz`（`framebuffer-50mhz-phase7.log`）。因此没有继续盲扫相位，也未修改生产源码。
