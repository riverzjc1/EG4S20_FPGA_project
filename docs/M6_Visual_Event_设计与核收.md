**23号功能核收已通过（2026-10-05）**：负责人已明确确认CUSTOM/数量隐藏、旧四首正常，以及Song05演出、Pause、Result、Replay正常；随后补充确认独立Song05 LISTEN音乐、演出及暂停恢复正常。23号按演出脚本功能版本归档；美术/特效观感仍待后期改进，Piano尚未实现。

# M6 Visual Event 独立补丁

开发基线：正式22号 `6556b27dce7b39e7519bce145dd33d7156be934c`。本补丁现已独立完成软件、时序及负责人实板功能核收，归档为23号功能版本；演出美术质量后期改进，M6.5尚未实现。23号使用本轮独立证据，不以22号板测代替。

## A. 当前架构与预算

20曲目录来自每槽A/B记录，内置01/02独立保留；选中TF曲的谱进入同一个1024-note双bank RAM。音频时间来自48kHz实际消费样本。静态UI已是PC资产，背景复用BMP→SDRAM双buffer→消隐切换，局部动画单独双buffer。事件不创建另一套媒体或像素渲染器。

基线 routed 16015 LUT/8150 FF/64 BRAM9K/5 DSP；setup +0.211 ns、hold +0.024 ns、TNS 0。BRAM已满，按[全工程审计](FPGA_RESOURCE_AUDIT.md)先逐组释放资源。A1先常量折叠预读阈值，A2尝试合并两个小只读资产目录，分别验证。所有新硬件共用原game/SD/pixel时钟，新增状态通过保持数据＋握手或现有帧快照跨域，不增加时钟或约束例外。

## B. EVENT v1 / TF v3（实施规格）

保留每槽两份16MiB bank、前8192字节元数据/谱、bank+16 PCM。旧TF v2完全兼容。新v3才启用扩展；老固件不会误认v3曲包。删除仍使用原v2墓碑。扩展仅用于03..20，不重写正式01/02媒体。

外层0..16：沿用M6TF、version、flags、chart packet length、sequence、audio sectors、header CRC16、commit。v3 flags仍仅删除bit0；模式能力放在独立CRC保护的扩展描述符。

| 扩展偏移 | 字段 |
|---|---|
| 32..35 | `M6EV` magic |
| 36 | 扩展版本1 |
| 37 | capability：bit0 PLAY、bit1 LISTEN；bit2 PIANO保留且本补丁拒绝 |
| 38 | event_count，0..128 |
| 39 | image_count，0..5 |
| 40..41 | EVENT payload CRC16-CCITT，初值FFFF |
| 42..61 | 必须0，避免未定义字段进入硬件 |
| 62..63 | 对32..61的CRC16 |
| 256..6419 | 原M6CT谱，PLAY必须存在；LISTEN-only允许length=0 |
| 6656..7679 | 最多128×8字节EVENT，按有效长度算CRC |

EVENT.DAT为连续8字节小端记录：sample_position uint32、opcode uint8、mode_mask uint8、arg uint16。mode_mask取1 PLAY、2 LISTEN、3两者。时间非递减，允许同sample多个不同命令；全部小于音乐样本数。首批opcode：1 BG_SET（arg=image ID，0..4）、2 BLACKOUT（0恢复/1黑）、3 SPECTRUM_MODE（0原样/1隐藏/2仅整体能量）、4 WAVE（持续毫秒1..2000）。FLASH/FADE/SHAKE/HUD_DIM不进入首批。

图片为PC编译的640×480、24-bit无压缩BMP，每张1801扇区；紧随补齐扇区的PCM。由描述符image_count和固定stride寻址，不存在逐曲RTL分支。BG_SET只请求新背景，已有完整前台帧保持到读入完成及消隐commit；实际切换延迟受SPI完整载图时间影响，不能把事件时间宣称为零延迟显示时间。第一版脚本须留出足够载图间隔。

PC写卡保持stage→完整字节/SHA回读→commit→回读；总长度不得跨16MiB bank。板端先检查两份header/扩展CRC，选择新记录，检查原谱及EVENT CRC/语法，再提交匹配的谱、音频、脚本metadata；失败回退匹配的旧bank。事件存储只在SELECT加载，PLAY期间只读；不承诺上传时继续游玩。

## C. 模块与接口

- PC：`visual_events.py`负责CSV/DAT与图片校验，现有`chart_cli.py song-build/song-import`增加可选参数，保留唯一写卡权威。
- `m2v_chart_tf`：复用扇区FIFO，在chart准备后读取固定EVENT区；输出event写地址/字节及最终metadata，CRC全部通过再送CMIT。
- `m2v_song_library`：保存当前曲capability、event_count、图片起始LBA；旧v2默认PLAY+LISTEN。20曲目录仍只保存可见位图，不复制播放器。
- `m2v_visual_events`：一个128事件存储＋sample比较执行器；session开始清零，Pause冻结，Replay从头；输出background ID、blackout、spectrum mode、wave状态。
- `m2v_system_top`：复用既有背景装载器；稳定事件背景描述符握手至SD域，不能让多位异步总线直接组合驱动。
- `m2v_game_scene`/资产合成器：视觉状态随帧快照提交；仅修改背景/频谱/演出层，Track/Note/判定/必要HUD在上方。

SELECT隐藏独立CUSTOM菜单项及普通音符总数，保留TF LOAD/TF FAIL故障反馈和上位机inspect统计。CUSTOM数据/导入命令不删，开发接口与存储仍兼容；普通用户以完整曲包换谱。capability阻止进入不存在的PLAY/LISTEN模式；Piano入口在M6.5实现完成前不出现。

## D. 验收顺序与状态

1. 架构/资源审查：最终候选保留A2/A3/A5/A7，A1/A4/A6因没有收益撤回，实测见审计。集成Visual Event后，`visual_event_sta_06`为15781 routed LUT（80.52%）、8805 FF、63 BRAM、5 DSP；最终setup +0.411/hold +0.030 ns，两项TNS0。生产输入哈希全部一致，以fix_hold后的s4_pr.timing与s4_phy.ts为准。
2. PC CSV→EVENT.DAT、inspect、song-build：已实现，21组工具回归通过；v3包计划明确提示22号不能识别。
3. RTL加载/CRC/回退/执行器：已实现。`visual_event_tf_03`通过10轮42扇区，包括事件CRC、合法CRC但非法操作、半包超时、匹配旧bank、LISTEN-only。
4. 目录/模式/显示集成：`visual_event_scene_02`通过Manual/Auto/LISTEN-only/模式拒绝/Pause/Replay/Result/3背景事件/帧快照CDC/内置双曲。`visual_event_pixels_01`以独立几何oracle核对31帧9523200像素，BLACKOUT/WAVE16/SPECTRUM及核心HUD保持正确。`visual_event_display_01`旧模式249帧76492800像素完全一致。
5. 演示包：`E:/FPGA_Sim/visual_event_demo_01/song05-visual-demo.zip`，现有Song05音乐/60点谱保留，3背景13事件；现已导入空Song05。`visual_event_full_01`已通过协议、UART、目录、旧双曲PCM、判定、菜单音效、板级按键适配、像素及旧曲真实SPI/SDRAM/HDMI链；snapshot测试曾因旧bundle宽度假设失败，修正测试后的`snapshot-width-fixed`已通过418次一致快照、1577次busy压力。原失败日志保留。
6. 新演出真实媒体：最终A7源码的`visual_event_full_01/real-media/visual_media`已完成真实SPI→3张BMP→官方SDRAM→HDMI/串行输出，所有功能断言通过；50439885个背景像素、57198259个HDMI像素、78229118个串行字，首局约5.2万PCM样本逐样本核对后进入Result，第二局LISTEN再核6600个。83项STA/媒体共同输入完全相同，当前综合输入0漂移。A7额外逐拍判定/5拍视觉延迟、16局游戏、双曲PLAY/Listen完整PCM各12480000样本通过。早期诊断长测保留，未用它替代最终源码结果。
7. 实际RTL截图：`E:/FPGA_Sim/visual_event_captures_01/rtl-contact-sheet.png`与7张PNG来自仿真器DUT输出，显示隐藏数量、BLACKOUT保留HUD、WAVE与频谱模式；背景是诊断图，不是实板照片或正式美术改版。
8. 实板：候选已Program Flash并Verify通过；负责人重新授权管理员写卡后，Song05已写入A bank（LBA393216、sequence1），100秒/60notes/3背景/13事件，staging与commit后完整回读通过。原03/04及其他目录记录、CUSTOM不变，前64MiB媒体SHA仍为`f275798577793b9432d87c85ca9f0996cfb9494214d32719d81cd8d3d6dbc91f`。已提示负责人断电换TF/HDMI核收，负责人已确认PLAY/LISTEN等实板项目正常，现以相同实测字节归档23号功能版本。源码按本次授权提交为网页审查候选；正式22号恢复文件保留。

测试脚本修正与原失败留档：原整套驱动在snapshot旧宽度断言处退出，修正后已独立重跑通过；继续运行的最终媒体DUT断言全部通过，但驱动被`#4000000000`的ModelSim有符号常量警告拦下，原非零退出及日志不改写为PASS。该超时写法现为`#(64'd4000000000)`，旧/新源逐字核对只差此一处，实际仿真证明两者都在4000000000 ns触发，新完整TB编译0警告。没有改DUT或功能断言，没有扩宽回归脚本的警告白名单，也没有声称修正TB后又跑了一小时整机。`software-acceptance.json`及`audit_candidate.py`据此合并功能通过、等价测试修正、输入哈希与routed STA；结论为“软件候选核收通过，含已说明的测试脚本修正”，原驱动失败单独保留。后续直接用已修正的统一脚本复跑。

真媒体测试范围：测试曲包含完整原Song05 PCM和3张真实BMP，测试专用事件压缩到约1秒内，以覆盖并发载图、不中断音频、黑屏/频谱/波纹、暂停与二次LISTEN。首局在3张图实际显示后强制跳到曲末检查Result，第二局核对至少6600个样本；不把该前缀/生命周期测试称为100秒Song05的完整HDMI播放。完整时长的PCM回归由Song01/02各四轮单独覆盖；Song05完整100秒演出仍要按实板步骤核收。正式演示包的0～27秒脚本没有被测试时间压缩覆盖。

Visual Event正式核收后再进入M6.5集成。Piano硬件历史审查确认当前是5×74HC165/40位串链（3.3V、H13时钟/H14装载/J14数据）；旧system_v3矩阵RTL不是当前接口，不能直接当已实现串链扫描器。Piano样例应使用可追溯音符/声部生成GUIDE与真正不含钢琴声部的PRACTICE，不能把同一音频改文件名冒充伴奏。

## 回退

22号完整恢复：`E:/FPGA_Sim/library_delivery_20261005_01`，正式bit SHA256 `75dbc7dc628fa002f0f55dc1019a5e8ab62a64cb75d781b5dbf946d6b44aaf68`。新包使用空槽演示，不覆盖03/04；Song05实际写入及Flash回读已完成，PLAY/LISTEN等实板核收反馈已补齐。

网页审查入口：[审查说明与证据](../projects/rhythm_game_m2_virtual/tests/2026-10-05-visual-event-review.md)。该目录归档最终STA/area、各项原始测试日志、脚本修正证明、TF回执、烧录日志及测试专用bit；没有把厂商加密核、完整TD数据库或原卡备份复制进Git。

## 负责人实板反馈（2026-10-05）

负责人已明确确认CUSTOM/数量隐藏、旧四首正常，以及Song05演出、Pause、Result、Replay正常；随后补充确认独立Song05 LISTEN音乐、演出及暂停恢复正常。23号按演出脚本功能版本归档；美术/特效观感仍待后期改进，Piano尚未实现。

负责人同时明确表示演出美术和特效观感不达预期，并要求留到后期修正。本轮记录为“功能已确认、效果质量待后续改进”，不继续扩展或重做美术。Piano目前尚未实现，只有接口审查，板上没有PIANO入口。

23号正式功能位流：[23_M6_VISUAL_EVENT.bit](../projects/rhythm_game_m2_virtual/tests/visual-event-evidence/23_M6_VISUAL_EVENT.bit)。恢复包：`E:/FPGA_Sim/visual_event_delivery_20261005_01`。
