**2026-10-25：[项目首页](../README.md) · [当前交接与下载](交接补全_2026-10-25.md)。** 正式23号保持；另有已完成仿真/STA的单板Piano候选，尚待实板核收。本次附件补齐钢琴源码和云端工具链，两份队友教程已同步。

**媒体与编译复现：[23号附件及分步操作](23号_媒体依赖与分步复现.md)。** 官样、五曲包、演出包、冻结TF媒体和实际routed工程已提供GitHub附件。

**队友 / AI agent 首读：[从GitHub开始交接与环境配置](队友交接_从GitHub开始.md)。** 最新功能基线、TD下载、外部依赖、板卡四文档和验证边界集中在此；下方按日期保留历史。

**2026-10-05：23号 Visual Event 功能版本已核收。** 在正式22号上新增共用PLAY/LISTEN演出脚本，隐藏独立CUSTOM与SELECT音符数量；保留20曲目录、双bank CRC与旧曲玩法。负责人确认隐藏项、旧四首、Song05演出/Pause/Result/Replay及独立LISTEN音乐/演出/暂停正常；Flash Program/Verify、TF空Song05导入和完整回读通过。routed15781 LUT（80.52%）/8805 FF/63 BRAM/5 DSP，setup +0.411ns、hold +0.030ns、TNS0；软件功能与时序核收含已明示的测试脚本等价修正，原驱动失败日志保留。正式23 bit与实测候选逐字节相同，SHA256 `1c49ec9ae9a6b99e57b4cb304cb86e8a0460f6f91d33e9989cc7c740617c0a82`。演出美术/特效观感不达预期，按负责人要求留到后期修正；M6.5 Piano尚未实现，只有接口审查。恢复包`E:/FPGA_Sim/visual_event_delivery_20261005_01`，精确Git见包内git-revision.json。先读[网页审查与证据](../projects/rhythm_game_m2_virtual/tests/2026-10-05-visual-event-review.md)、[资源审计](FPGA_RESOURCE_AUDIT.md)。

**2026-10-04 M5 Hybrid 当前候选：16号。** Song01正式静态底图+RGB565透明局部30 FPS（64×32源/128×64显示）+原实时环形频谱/M3，P/G/M移到底部，未删减Song01的84个音符。整机SPI/SDRAM/PCM/local、压力/暂停/Replay/双曲回归及routed通过：13151 LUT/5006 REG/28 BRAM/4 DSP，setup+0.116ns、hold+0.003ns、TNS0。新媒体在LBA81920；本轮未写卡/下载/板测，V03备份保留。[交付与恢复](M5_混合动态视觉补丁_2026-10-04.md)。本轮按授权精确提交并推送，Git以发布目录git-revision.json核收。下方旧入口保留历史状态。

# FPGA 项目文档入口

双曲主题UI／独立欣赏候选：青绿科技Song01、蓝天阳光金Song02，球体直接融合AI背景，无局部暗影遮罩。SELECT KEY2游戏、KEY3 LISTEN；各自四帧2FPS右上球体呼吸，成功PCM样本驱动、Pause冻结，非实时能量球。游戏保留四键84/双键60、判定/Auto/真实环形频谱。V02实板出现黑背景，已拒收并保留；V03修复SD初始化请求丢失和板级SELECT KEY3掩码，补充即时初始化真实SPI/板级接线回归。routed12550 LUT/4730 REG/20 BRAM/4 DSP，setup+0.213/hold+0.011ns、TNS0。TF已验证内容保持不变，14号V03 SRAM候选生成，即时初始化与完整并发媒体回归通过，负责人已反馈V03“看起来还行”，总体观感认可；长测/控制项未逐项记录。当前为本地可审阅修改。[说明](双曲主题UI与独立欣赏模式_2026-10-04.md)。

Song02双键选曲补丁：Song01四键40秒/84颗保持；Song02完整90秒、60颗派生试玩谱面、KEY1/KEY4，原120颗存档。SELECT的KEY4换曲、KEY2开始；23-bit样本/17-bit实际时间，背景/PCM独立地址。TF前26MiB已备份，新增两区写入与全部未改区域核对通过。routed12646 LUT/4644 REG/20 BRAM/4 DSP，setup+0.226/hold+0.004ns、TNS0。12号SRAM候选已生成，实板完整90秒/双键核收待人工；下方为历史版本。 [交付报告](M5_Song02双键选曲补丁_2026-10-04.md)。

当前M5候选：[歌曲视觉包与序列帧基础设施](M5_歌曲视觉包与序列帧基础设施交付报告_2026-10-04.md)。Song01统一metadata，TITLE四帧2FPS后台装载/消隐交换，PLAY保留静态背景＋M4.1/M3。routed12261 LUT/4617 REG/20 BRAM/4 DSP，setup+0.121/hold+0.003ns、TNS0。TF动画区已备份、写入并全量回读；Windows G:0MB为原始扇区格式，不要格式化。M4.1实板已由负责人确认，M5 SRAM动画待人工核收。下方为历史状态。

当前正式候选：[M4.1 顶部判定布局补丁](M4.1_顶部判定提示布局补丁_2026-10-04.md)。判定字移到顶部，移除填充框，BIG→NORMAL→消失；中央音乐视觉不再被判定遮挡。12178 LUT/4524 REG/20 BRAM/4 DSP，setup+0.135/hold+0.003ns、TNS0。M4实板六项已核收，M4.1顶部布局待下载后补核。下方版本按历史保留。

当前正式候选：[M4中央能量核心与16方向环形频谱](M4_中央能量核心与环形频谱交付报告_2026-10-04.md)。默认开启，M3玩法/640×480保留；routed12250 LUT/4538 REG/20 BRAM/4 DSP，setup+0.355/hold+0.003ns、TNS0。[M4回归入口](../projects/rhythm_game_m2_virtual/tests/2026-10-04-m4-energy-ring.md)。M4实机律动待核收；M3工程完成、正式手感待外接控制器补验。下方M3等入口为历史版本。

历史M3候选：[M3左右夹逼＋键块蓄力](M3_左右夹逼节奏提示交付报告_2026-10-03.md)。600ms/16档、仅最近音符，完整歌曲/Auto/判定不变；最终routed10609 LUT / 3999 REG / 20 BRAM / 0 DSP，setup+0.139ns / hold+0.003ns、TNS0。实板核收待人工。[M3回归/证据入口](../projects/rhythm_game_m2_virtual/tests/2026-10-03-m3-converge-charge.md)。

M2历史候选入口：[M2完整歌曲节奏闭环报告（含SW3实时AUTO与粗体反馈）](M2_完整歌曲节奏闭环交付报告_2026-10-03.md)。40秒/84notes/sample主时基，640×480全屏补偿，最终routed+0.336/+0.003ns。07_M2候选、TF与自动回归已准备，M2实机核收待人工；[运行/证据入口](../projects/rhythm_game_m2_virtual/README.md)。下方历史入口保留。


[M1正式视听基线交付](M1_正式视听基线_2026-10-03.md)：正式背景与Demo PCM已接入，TF写后读回/回归/内部STA通过，SRAM及实际显示器核收待人工。
**2026-10-03 UI 本轮入口：[640×480 视觉基础设施](UI_视觉基础设施_640x480_2026-10-03.md)**。新增PLAY判定字图/数字HUD、RESULT数字与MAX COMBO、菜单边框/光标及BMP资源规范；回归和板级routed通过（setup +0.581ns、hold +0.003ns）。新版UI尚未下载/板测，原四键候选实板记录继续有效。

**2026年10月2日最新入口：[项目全量交接](项目全量交接_2026-10-02.md)**。原赛题板已到手，FA303迁移停止；文档汇总当前下载器问题、全部工程与官样位置、仿真/时序证据、下载包、扩展及接续路线。下载器已正常识别，媒体图像/声音与四键练习已实测推进，暂停和复位通过；当前板级内部setup +0.784 ns、hold +0.011 ns。最新进度见[项目总览](项目总览_当前口径.md)和[板级记录](../projects/rhythm_game_m2_virtual/tests/2026-09-23-board-smoke-prep.md)。钢琴支线当前版本为[Acompact v007说明](25键钢琴_v007_打印公差与装配定版_2026-09-30.md)。

历史候选：[FA303替代板资料审查与TD转换](FA303替代板资料审查与TD转换_2026-09-30.md)。EG4X20闪灯例程和游戏场景转换试验保留；完整SDRAM/HDMI迁移未完成，不再作为当前主线。

先看[仿真与实现证据索引（2026-09-23）](仿真与实现证据索引_2026-09-23.md)，区分当前 A2 验收、旧版 S4 整机长测及仍开放的时序项。其余入口按以下顺序阅读：

1. [项目总览与已有资产](项目总览_当前口径.md)：当前方向、能力边界、目录与证据。
2. [仿真推进路线](仿真推进路线_2026-09-22.md)：当前任务顺序、统一运行命令、完成与待办。
3. [SDRAM 控制器实测](../projects/official_example_validation/tests/2026-09-22-sdram-controller-validation.md)：本次新增的读写/刷新测试、失败对照与时序诊断。
   [S2真实帧缓存实测](../projects/rhythm_game_m2_virtual/tests/2026-09-22-sdram-framebuffer.md)：更进一步的完整BMP/SDRAM/扫描集成、受限停顿、帧边界切换与刷新修正。
   [S3游戏/音频/OSD实测](../projects/rhythm_game_m2_virtual/tests/2026-09-22-s3-game-audio.md)：音符消除、帧边界一致快照、48 kHz时基、四段频谱与真实缓存叠加。
   [S4整机仿真实测与核收](../projects/rhythm_game_m2_virtual/tests/2026-09-22-s4-system.md)：真实SPI载图、统一生命周期、完整HDMI音视频与串行收端；属于旧版全链路证据。
   [S4读 FIFO BRAM 修复与新证据](../projects/rhythm_game_m2_virtual/tests/2026-09-22-s4-read-fifo-bram-fix.md)：修复后 S2/S3/S4 回归、TD 资源与 routed 时序；`audit_s4_results.ps1` 同时核查旧日志和新归档。
   [A2 音符坐标时序修复与当前证据](../projects/rhythm_game_m2_virtual/tests/2026-09-23-s4-a2-renderer-timing.md)：差分、S2/S3/S4 生命周期回归与 TD routed；当前版本的整机长测未完成。
   [板级首下载自检](../projects/rhythm_game_m2_virtual/tests/2026-09-23-board-selftest.md)：已归档时序通过的数码管测试位流，板到后先验证供电、下载器、晶振与引脚。
   [板级媒体冒烟准备](../projects/rhythm_game_m2_virtual/tests/2026-09-23-board-smoke-prep.md)：TF 测试镜像、官样引脚与诊断位流；SDRAM 组时序仍失败，不作最终交付。
4. [2026-09-22 全项目审查与整理](项目资产审查与整理_2026-09-22.md)：GitHub、Notion、本地盘点、清理清单与恢复。
5. [早一轮技术交接](交接报告_2026-09-22_无板卡验证与下一步.md)：保留当时详细实验结果，后续状态以总览和仿真路线为准。
6. [备份索引](备份索引_2026-09-22.md)：整理前源码 ZIP。
7. [下一对话核收交接](交接提示词_给下一个AI.md)：先核对证据与源码哈希，再按需复跑。

> **`audit_s4_results.ps1` 退出码语义**（三处文档口径一致）：
> `0` = 归档证据完好**且**当前工作树与已验收版本一致；
> `2` = 归档证据完好、但当前源码已偏离 —— **旧证据仍然有效，不能单凭它验收当前源码**；先查证据索引中的新版本核收结果；
> `1` = 真实失败（证据被篡改、用例缺失，或必需 PASS 标记缺失）。
> 核验退出码请用 `-File` 或会话内直接调用（`& .\projects\rhythm_game_m2_virtual\scripts\audit_s4_results.ps1`）；
> **不要用 `powershell -Command "& '...'"`** —— 它不会忠实传递 `exit N`，会把 2 映射成 1。

其他文档按用途保留：

| 用途 | 入口 | 使用边界 |
|---|---|---|
| 工程纪律 | [AGENTS.md](../AGENTS.md) | 保留仿真/时钟域/约束/提交规则 |
| 完整设计参考 | [主方案](作品技术方案-主方案-四键下落式音游平台.md)、[队友说明](给队友_技术链路与可行性审视_v1.md) | 早期计划，不覆盖最新基础媒体要求 |
| 对外沟通 | [报名简介](作品简介_报名版.md)、[老师说明](给老师_项目说明_v1.md)、`项目说明_v1.docx`、`给贤弟_比赛方案介绍.html/pdf` | 项目目标，不作为完成证据 |
| 板卡与控制器 | [板卡总览](BOARD_SUMMARY.md)、[GPIO](GPIO_INTERFACE.md)、[机械需求](MECHANICAL_REQUIREMENTS.md)、[机械设计](MECH_DESIGN_BRIEF.md)、[待确认项](OPEN_QUESTIONS.md) | 保留原始来源和 UNKNOWN/CONFLICT，不凭整理擅自消项 |
| 具体测试 | `../projects/*/tests/` | 历史报告按日期与具体目标区分 |

本地 `doc/refs/` 是板卡原始上传资料，`docs/` 是核心文档，两者用途不同，不能把 `doc/` 当作误拼写目录删除。
