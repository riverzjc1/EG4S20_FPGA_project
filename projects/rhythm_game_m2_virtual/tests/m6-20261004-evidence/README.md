# M6 自动回归与实现证据

基线19 / 9ded6a1。工程闭环已通过自动回归和 routed；20号 bit 已生成。按负责人最新要求，尚未下载到实板，实际效果留待下一步人工核收。

| 目录 | 原始运行路径 | 结果 |
|---|---|---|
| upload-game | E:/FPGA_Sim/m6_all_cache_04 | PC6组、protocol58检查/5commit、115200 UART、16局游戏/46检查 PASS |
| builtin-pcm | E:/FPGA_Sim/m6_builtin_cache_03 | CUSTOM_ENABLE=1、双曲完整PCM四局Auto+四局LISTEN PASS |
| manual-boundaries | E:/FPGA_Sim/m6_manual_final_03 | 正式226手动两局/边界；520点旧容量 PASS |
| m3-m4-cdc | E:/FPGA_Sim/m6_m3_m4_final_03 | M3 2575、M4 6451200pixels、快照418 coherent commits PASS |
| menu-audio | E:/FPGA_Sim/m6_audio_final_03 | 真PCM菜单/Intro/SFX和三组动画压力 PASS |
| board-adapter | E:/FPGA_Sim/m6_adapter_pll_06 | 实际board adapter、PLL reset停钟的boot/reboot与KEY/SW接线 PASS |
| real-media | E:/FPGA_Sim/m6_s4_cache_03/m6_media/td_project | 真115200 UART→SPI→官方SDRAM/PCM→CUSTOM PLAY/Pause PASS |
| implementation | E:/FPGA_Sim/m6_sta_09/td_project | Routed setup+0.108/hold+0.024ns，TNS0；bitgen PASS |

158项仿真RTL/约束 SHA256 见 `rtl-input-audit.json`，56项生产输入见 `routed-input-audit.json`，全部与最终工作区一致。生产输入与仿真子集重叠而非总共214个独立源。有效日志、do/TCL、输入记录与report均在对应目录；完整TD db/官样源在交付恢复包，避免将大型二进制实现数据库提交Git。

`implementation.json` 固定资源、时序、bit路径/哈希和实板状态。原SDC与19相同，最终exception报告无新增例外；ADC只新增F12 UART RX/D12 TX。正式ROM、音乐视觉/能量与动画源同19，字体与PLAY绘图分支未改。

完整回归入口 `scripts/run_m6_regression.ps1` 聚合本轮已经逐项通过的子入口。综合入口 `run_board_smoke.ps1 -RunRoot <fresh ASCII path> -PlaceHoldFix high -HighTiming`；需要 TD6.2.168116 和原官方HDL，仿真必须使用英文路径。重新实现成功仍须读最终 setup/hold/TNS，脚本退出0本身不是时序验收。

旧试验 `m6_sta_01..08` 及其工具查询/崩溃记录仍留在本地诊断路径；原晶振独立clock网的hold失败未生成交付bit。最终09使用现有零相位50MHz PLL输出及官方fix_hold，无临时min-delay约束。TD官方IP的既有undriven/模型warnings及BRAM层级leaf sum提示均保留在原日志，权威资源总数46BRAM，不宣称工具日志零warning。
