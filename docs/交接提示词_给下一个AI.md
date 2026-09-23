# 新对话核收入口｜2026-09-22 S4仿真完成

> **2026-09-23 A2 更新**：音符纵坐标改写后，TD routed 像素时钟组 WNS=+1.166 ns；全设计 WNS=-6.699 ns，剩余违例在 SDRAM 时钟组。A2 差分、S2、S3、S4 生命周期通过；本轮整机长测中止，不能把旧版整机 PASS 算作新版本 PASS。独立证据和核收入口见 [A2 报告](../projects/rhythm_game_m2_virtual/tests/2026-09-23-s4-a2-renderer-timing.md)。下文较早的时间点均为历史记录。

> **后续核验更新**：新对话已独立重跑 S4 全部七项，包括整机长测（18分18秒、最终计数一致），见 [独立核验](../projects/rhythm_game_m2_virtual/tests/2026-09-22-s4-independent-acceptance.md)。用户随后授权电脑端硬件时序验收，并明确板卡尚未到手。TD 诊断封装综合成功但布局容量失败：18349 LUT，5758/4900 MSlice；综合 WNS=-29.340 ns，无 routed STA。读 FIFO 参数单变量对照确认 BRAM 推断问题，未将改变延迟的对照合入功能源码。详见 [时序核验](../projects/rhythm_game_m2_virtual/tests/2026-09-22-s4-timing-audit.md)。以下保留最初交接；“未综合新顶层”应按此更新区分诊断封装与板级顶层。

> **2026-09-23 再更新**：读 FIFO 已正式改为同步读 BRAM 模式，S2/S3/S4 整机回归通过；TD 完成布局布线，综合 9520 LUT、3595 寄存器、18 BRAM9K，routed setup WNS=-20.854 ns，像素算术路径仍未收敛。[修复报告及新证据](../projects/rhythm_game_m2_virtual/tests/2026-09-22-s4-read-fifo-bram-fix.md) 已入库；下文原交接是历史口径，不能覆盖此更新。

用户要求完成S4仿真，之后自行新开对话核收。当前停在验收点；请先独立核查证据，不自动继续综合、下载、板测或扩功能。未执行Git提交/推送，保留工作区全部既有改动。

## 阅读顺序

1. 根目录 `AGENTS.md`。
2. [S4实测报告](../projects/rhythm_game_m2_virtual/tests/2026-09-22-s4-system.md)：结果、运行目录、故障对照与限制。
3. [S4接口与核收](S4_整机仿真接口与核收.md)：模块链路、时钟、地址图与验收清单。
4. [当前总览](项目总览_当前口径.md)、[仿真路线](仿真推进路线_2026-09-22.md)。历史资产与恢复查 [整理报告](项目资产审查与整理_2026-09-22.md)。

## 先核收，再决定是否重跑

在仓库根目录运行：

```powershell
# 只核对归档日志、当前源码/依赖的SHA-256，不冒充重新仿真
& .\projects\rhythm_game_m2_virtual\scripts\audit_s4_results.ps1
# 如需独立复跑S4全部7项（整机长链路本机约20分钟）
& .\projects\official_example_validation\scripts\run_all_simulations.ps1 -Suite System
# 或单独重跑真实SPI整机
& .\projects\rhythm_game_m2_virtual\scripts\run_s4_validation.ps1 -Cases system
```

**`audit_s4_results.ps1` 退出码语义**：`0` = 归档证据完好**且**当前工作树与该归档版本一致；`2` = 归档证据完好、但当前源码已偏离 —— **旧证据仍然有效，不能单凭它验收当前源码**（请查 [A2 证据索引](仿真与实现证据索引_2026-09-23.md)）；`1` = 真实失败（证据被篡改、用例缺失，或必需 PASS 标记缺失）。

核验退出码请用 `-File` 或会话内直接调用；**不要用 `powershell -Command "& '...'"`** —— 它不会忠实传递 `exit N`，会把 2 映射成 1。

核查 `projects/rhythm_game_m2_virtual/tests/s4-evidence/` 下的23份历史测试日志、原始运行源码清单、当前源码快照和 `audit-manifest.json`；同一脚本还核查 `s4-fifo-bram-evidence/` 下的修复后 S2/S3/S4 和 TD 报告。最终整机必须出现 `PASS: S4 system SPI sectors=`，中途的单张BMP写入PASS不代表整机完成。三个负例应在指定像素/包校验断言失败，不能以任意编译错误冒充预期失败。

## 已完成的结果

- 真实SPI主机→BMP→官方SDRAM控制器/原始ISSI参考模型→游戏/频谱OSD→官方HDMI核→官方串行器/ODDR→独立收端，完整顶层为 `projects/rhythm_game_m2_virtual/src/hdl/m2v_system_top.v`。
- 长链路：5406扇区、3次完整载图、45个背景帧（13824000像素）、20275177个HDMI像素、53219个双声道样本、27719152组四通道串行符号、55121次刷新通过；手动/自动切换0→1→0。
- 独立HDMI正例、SOF/像素/包BCH三个负例、六态与第二局、音频CDC通过；原10项媒体及S3五项/真实缓存OSD回归通过。
- 官方RGB桥EOL和HDMI核SOF对齐问题用项目适配层修正，保留错位负例；未改厂商加密源和器件模型，未关闭时序检查。
- 最终整机目录 `E:\FPGA_Sim\s4_20260922_165815\system`；1.108768505 s仿真用时20分11秒，Errors=0、Warnings=38（厂商模型已知来源，详见报告）。本次运行44项输入哈希与最终实现一致。

## 不得误写为完成

- 生产lab_ex5基线WNS=-6.699 ns仍开放；270°/6 ns相移只是理想功能仿真候选，生产PLL未更新。未做新顶层TD资源/STA、约束、下载、Flash或板测。
- 整机真实时钟覆盖载图与游戏开始/暂停恢复，完整六态和结算/第二局用同一场景模块的加速专测；没有宣称真实时钟HDMI链路跑完2.6 s整场游戏。
- SD仅SDHC裸扇区BMP；HDMI覆盖RGB/24bit双声道48 kHz，不包含FAT、全卡兼容、EDID/HDCP/CEC或电气合规。
- 仍为固定验收谱与四音符测试音；UART/MIDI编辑载谱、Auto-Play游戏、复杂有声曲、板级自动启动须另行实现/验收。
- 每次运行原始manifest记录当时源码；当前核收快照另存。早期单元测试与最终运行脚本存在记录明确的优化参数差别，不能把历史manifest改成今天的哈希。哈希核收不是独立重跑证明。
- 本轮只在本地实现并同步Notion状态，没有commit/push；远端5dbc002为此前已核对基线，不能拿它代替最新工作区。

过期W1交接已在仓库旁 `../FPGA_垃圾隔离_2026-09-22/workspace/docs/交接提示词_给下一个AI.md` 保留；不要删除隔离目录或还原本轮成果。
