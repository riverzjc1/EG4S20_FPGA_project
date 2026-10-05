**23号功能核收已通过（2026-10-05）**：负责人已明确确认CUSTOM/数量隐藏、旧四首正常，以及Song05演出、Pause、Result、Replay正常；随后补充确认独立Song05 LISTEN音乐、演出及暂停恢复正常。23号按演出脚本功能版本归档；美术/特效观感仍待后期改进，Piano尚未实现。

# Visual Event 网页审查入口（2026-10-05）

本提交归档已核收的 M6 后置补丁23号功能版本，原M6开发基线为22号、`6556b27dce7b39e7519bce145dd33d7156be934c`。Flash Program/Verify、TF Song05 导入与完整回读通过，负责人已确认PLAY/LISTEN等功能；演出美术质量待后期改进。M6.5 Piano 仅接口审查，尚未实现。

## 从哪里开始审查

1. [补丁协议、架构与核收边界](../../../docs/M6_Visual_Event_设计与核收.md)：EVENT记录、TF v3、CRC/旧bank回退、CDC、兼容与测试范围。
2. [全工程资源审计](../../../docs/FPGA_RESOURCE_AUDIT.md)：完整Top20、相对22号增长、14类RTL问题审查、各项优化Before/After和撤回原因。
3. [PC工具说明](../tools/m6_chart/README.md)：CSV、MIDI、曲包、演出事件、写卡与删除；仍复用一套上位机。
4. [人工核收步骤](../../../docs/M6_Visual_Event_人工核收草案.md)：旧四曲回归、Song05演出、Pause/Result/Replay与LISTEN。
5. [Piano接口审查](../../../docs/M6.5_Piano_接口审查与实施顺序.md)：实际40位HC165键盘接口、资源约束及后续顺序。

## 当前结果

| 项目 | 结果 |
|---|---|
| 显示/玩法 | 隐藏独立CUSTOM及SELECT的音符总数；已有视觉、音频与判定语义保持 |
| 演出 | 共用BG_SET、BLACKOUT、SPECTRUM_MODE、WAVE；PLAY/LISTEN能力位；128事件、最多5图，16MiB bank约束保持 |
| 综合 | 15014 LUT、8550 FF、63 BRAM9K、5 DSP |
| 最终routed | 15781 LUT（80.52%）、8805 FF、63/64 BRAM9K、5 DSP |
| 最终STA | setup +0.411 ns；hold +0.030 ns；STNS/HTNS均0；无放宽SDC |
| 冻结画面 | 249帧、76492800像素等价；新增效果31帧、9523200像素 |
| 音频/判定 | A7双曲PLAY/Listen各12480000 PCM样本；226/1024谱、Manual/Auto/Pause/Result/Replay通过 |
| 最终实际媒体仿真 | SPI→3张BMP→官方SDRAM→HDMI；50439885背景像素、57198259 HDMI像素、78229118串行字；连续PCM、Pause、Result、第二局LISTEN通过 |
| 写Flash | EG4S20BG256，Program Flash与Verify均通过 |
| 写TF | Song05 A bank，LBA393216，sequence1；100秒/60notes/13事件/3图；staging及commit后完整回读通过 |
| 原资源保护 | 03/04及其他目录记录、CUSTOM前后相同；前64MiB媒体SHA不变 |
| 新实板功能 | 负责人明确确认隐藏项、旧四首、Song05 PLAY/LISTEN演出、暂停、Result/Replay正常；特效观感待后期改进 |

最终时间报告是显式fix_hold之后的[s4_pr.timing](visual-event-evidence/s4_pr.timing)和[s4_phy.ts](visual-event-evidence/s4_phy.ts)，不是route自动生成的旧final_timing.rpt。[最终面积](visual-event-evidence/s4_phy.area)、[综合层级](visual-event-evidence/s4_gate.area)、[Top20数据](visual-event-evidence/lut-analysis.json)、[RAM推断核查](visual-event-evidence/ram-inference.log)均保留。

## 测试证据与限制

[合并软件核收记录](visual-event-evidence/software-acceptance.json)给出逐项日志、哈希和83项STA/最终媒体共同输入的0差异核对。文件中的E盘路径是原始运行位置；本目录[regression](visual-event-evidence/regression)按运行目录名保留对应日志与输入清单。官样加密核、EDA安装、完整数据库和原始媒体依赖仍在本机，GitHub快照不代表可以在没有这些依赖时直接重跑。

原整套驱动不是一次零退出通过：snapshot测试曾使用过期bundle宽度，修正后重跑通过；最终媒体功能断言全部通过，但驱动因`#4000000000`的ModelSim有符号常量警告退出。现只把该超时字面量改成`#(64'd4000000000)`，独立实际仿真证明新旧都在4000000000 ns触发，完整修正TB编译0警告；DUT与功能断言没变，原失败日志保留，没有扩大警告白名单。见[修正证明](visual-event-evidence/watchdog-repair.json)与[testbench-repair](visual-event-evidence/testbench-repair)。没有声称修正TB后又重跑一小时整机；此处记录的是功能通过加等价测试脚本修正的合并核收。

Song05真媒体用完整原PCM/真实BMP，但测试事件时间压缩，首局在三图实际显示后强制跳到末尾检查Result，第二局核对6600样本；不是100秒Song05完整HDMI播放。正式演示包保留0～27秒脚本，完整100秒实板效果仍待核收。

## 板测文件

- [测试专用bit](visual-event-evidence/TEST_ONLY_M6_VISUAL_EVENT.bit)：SHA256 `1c49ec9ae9a6b99e57b4cb304cb86e8a0460f6f91d33e9989cc7c740617c0a82`，651756字节。
- [Flash烧录与Verify日志](visual-event-evidence/program-test-only.log)、[板测manifest](visual-event-evidence/board-test-manifest.json)。
- [TF导入回执](visual-event-evidence/tf/submission.json)、[导入前目录](visual-event-evidence/tf/library-before.json)、[导入后目录](visual-event-evidence/tf/library-after.json)、[旧bank备份哈希](visual-event-evidence/tf/backup-sha256.json)。16MiB原卡备份保留本地，不重复上传到Git。
- 正式22号回退bit SHA256：`75dbc7dc628fa002f0f55dc1019a5e8ab62a64cb75d781b5dbf946d6b44aaf68`；本地完整恢复包：`E:/FPGA_Sim/library_delivery_20261005_01`。
- 本轮完整候选恢复包：`E:/FPGA_Sim/visual_event_review_20261005_01`；写卡旧bank：`E:/FPGA_Sim/visual_event_card_20261005_01/backup`。

## 实际RTL像素预览

以下图来自仿真DUT输出。彩色底图是测试诊断输入，不是新正式美术；它用于查看隐藏音符数、背景BLACKOUT、WAVE以及频谱模式是否保留必要HUD。

![RTL诊断像素预览](visual-event-evidence/rtl-contact-sheet.png)

## 负责人实板反馈（2026-10-05）

负责人已明确确认CUSTOM/数量隐藏、旧四首正常，以及Song05演出、Pause、Result、Replay正常；随后补充确认独立Song05 LISTEN音乐、演出及暂停恢复正常。23号按演出脚本功能版本归档；美术/特效观感仍待后期改进，Piano尚未实现。

负责人同时明确表示演出美术和特效观感不达预期，并要求留到后期修正。本轮记录为“功能已确认、效果质量待后续改进”，不继续扩展或重做美术。Piano目前尚未实现，只有接口审查，板上没有PIANO入口。

23号功能位流：[23_M6_VISUAL_EVENT.bit](visual-event-evidence/23_M6_VISUAL_EVENT.bit)；[正式功能版本manifest](visual-event-evidence/formal-release.json)。
