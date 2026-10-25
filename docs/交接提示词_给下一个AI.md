**2026-10-25 接续：** 先读[当前交接与下载](交接补全_2026-10-25.md)。正式23号不变；10月13日单板Piano已有可复现候选，BRAM32K映射/仿真和routed STA通过，尚待实板核收。教程和候选源码分别提供附件，副板规则与Type-C讨论已归纳。下面保留各日期的历史状态。

**队友 / AI agent 首读：[从GitHub开始交接与环境配置](队友交接_从GitHub开始.md)。** 最新功能基线、TD下载、外部依赖、板卡四文档和验证边界集中在此；下方按日期保留历史。

**2026-10-05：23号 Visual Event 功能版本已核收。** 在正式22号上新增共用PLAY/LISTEN演出脚本，隐藏独立CUSTOM与SELECT音符数量；保留20曲目录、双bank CRC与旧曲玩法。负责人确认隐藏项、旧四首、Song05演出/Pause/Result/Replay及独立LISTEN音乐/演出/暂停正常；Flash Program/Verify、TF空Song05导入和完整回读通过。routed15781 LUT（80.52%）/8805 FF/63 BRAM/5 DSP，setup +0.411ns、hold +0.030ns、TNS0；软件功能与时序核收含已明示的测试脚本等价修正，原驱动失败日志保留。正式23 bit与实测候选逐字节相同，SHA256 `1c49ec9ae9a6b99e57b4cb304cb86e8a0460f6f91d33e9989cc7c740617c0a82`。演出美术/特效观感不达预期，按负责人要求留到后期修正；M6.5 Piano尚未实现，只有接口审查。恢复包`E:/FPGA_Sim/visual_event_delivery_20261005_01`，精确Git见包内git-revision.json。先读[网页审查与证据](../projects/rhythm_game_m2_virtual/tests/2026-10-05-visual-event-review.md)、[资源审计](FPGA_RESOURCE_AUDIT.md)。

**2026-10-05：22号 M6 正式核收通过。** 负责人确认TF FAIL修正后Song03/04显示及播放正常；先前已确认Manual、SW3 Auto、Pause、Result/Replay及Song01/02画面声音正常。完整自动回归、真实SPI/SDRAM/HDMI媒体仿真、249帧76492800像素冻结等价检查通过。routed 16015 LUT（81.71%）、8150 REG、64 BRAM9K、5 DSP；setup +0.211ns、hold +0.024ns、两项TNS 0。Program Flash及回读Verify通过。正式bit与实测第二候选逐字节相同，SHA256 `75dbc7dc628fa002f0f55dc1019a5e8ab62a64cb75d781b5dbf946d6b44aaf68`。恢复包 `E:/FPGA_Sim/library_delivery_20261005_01`，bit在 `download/22_M6_TF_LIBRARY20.bit`；精确Git及远端SHA见恢复包git-revision.json。后续Visual Event/Piano从此冻结版本独立推进，不以新开发覆盖本次核收证据。

**2026-10-05 M6TF 当前工程候选：21号，实板冷启动／游玩待核收。** 按负责人最新决定：程序一次固化Flash，谱面通过PC读卡器保存在TF；无需同时插Type-C与HDMI，断电换线／插卡后自动读CUSTOM。一个1024-note槽绑定现有Song01/02，支持CSV/text/MIDI初稿→编译→tf-import／tf-delete，UART即传RAM仍兼容。真实G:卡已完成A4→B16→STRESS1024→DELETE→A4及完整回读，最终CUSTOM-A4、sequence6；前64MiB音乐美术hash完全一致。routed18292LUT/6726REG/47BRAM9K/5DSP/2GCLK，setup+0.065／hold+0.038ns／两项TNS0；55设计输入一致，无新增SDC例外。TF 15局56项97扇区／实际CMD17／完整媒体及内置双曲等已通过，完整自动回归全部通过。21bit已生成，未Program/Verify Flash或板端核收；19/20回退、五曲原包保留。仅扩TF64MiB后16KiB CUSTOM区，不改视觉/字体/正式84/226双谱、LISTEN、M3/M4/MENU。恢复包 E:/FPGA_Sim/m6tf_delivery_20261005_01/；精确Git以其git-revision.json核收。[M6TF报告／命令／实机步骤](M6TF_TF持久谱与删谱_2026-10-05.md)。以下版本按历史保留。

**2026-10-04 M6 工程交付：20号候选，实板验收待下一步。** 固定19号/`9ded6a1`视觉与正式84/226双谱，新增1024-note易失CUSTOM槽：CSV/text或MIDI初稿→编译→115200 UART→CRC/atomic commit→原Manual/Live Auto/Pause/Result/Replay。PC工具、三张测试谱、真实UART/SPI/SDRAM/PCM与双曲完整回归通过；routed17908LUT/6232REG/46BRAM/5DSP，setup+0.108/hold+0.024ns，TNS0，56生产输入一致，原SDC无新增例外。游戏复用现有PLL零相位50MHz，启动计数保留晶振。20bit已生成，按负责人要求尚未下载/板测，不写TF/Flash；19回退及五曲候选原包保留。[M6报告](M6_可编辑谱面UART闭环报告_2026-10-04.md) / [人工核收](M6_实机核收与恢复_2026-10-04.md)。恢复包 E:/FPGA_Sim/m6_delivery_20261004_01/；精确Git以其git-revision.json核收。以下版本按历史保留。

**2026-10-04 M5.3 当前候选：19号。** SELECT只切标签，进入曲目再加载背景；真实SPI/SDRAM连续21次选曲保持待机音频。Song01生成切面水晶纹理/亮度频谱，Song02外尾上翘弯线＋完整尖头条状频谱羽片，保留球体local30、84/226谱面及历史60/120。TF沿18七区无需写卡。routed15421LUT/5078REG/40BRAM/4DSP，setup+0.179/hold+0.011ns/TNS0，54输入一致，原约束不变；新增50MHz官方BUFG。19仅生成，未自动下载/板测，18/17/16/V03回退保留。[报告/预览/恢复](M5.3_稳定选曲与水晶羽翼_2026-10-04.md)。以下按版本保留历史。

**2026-10-04 M5.2 当前工程候选：18号。** 负责人已确认下载17号，反馈入场/动画不够明显；本轮两首歌改为球体内部local30（64×64源/128×128显示，青色晶核/金色太阳核），INTRO4秒＋3秒显示预热，TITLE像素静态，加入15.75秒待机音乐和轻菜单/判定音。正式Song02仍226颗，历史60/120保留。TF七区6.874112MB已写入，前64MiB完整回读且其余字节保持；54编译输入一致，routed14319LUT/5068REG/40BRAM/4DSP，setup+0.123/hold+0.011ns/TNS0。18号尚未下载/实板核收，菜单FIFO循环可能短静音，主观美术/音色待核收；17/16/V03保留。[报告与恢复](M5.2_活体晶核与待机音效返工_2026-10-04.md)。以下按历史保留。 换电脑带 E:/FPGA_Sim/m52_delivery_20261004_01 完整恢复包；源码推送不代表包含本地TD工程和TF镜像。

**2026-10-04 最新接续：先读 [M5.1交付](M5.1_正式动态视觉与Song02正式谱面_2026-10-04.md)。** 17号工程候选/实卡Intro增量已准备；TITLE稳定、LISTEN细环与local30、Song02正式226颗。V03/16号回退保留，未下载新bit/板测。恢复包 E:/FPGA_Sim/m51_delivery_20261004_01/ 含TF写前/写后和完整routed，最终Git SHA见包内git-revision.json。以下较早“尚未提交”和2FPS/60颗内容为历史，勿混为当前。

**2026-10-04 M5 Hybrid 当前候选：16号。** Song01正式静态底图+RGB565透明局部30 FPS（64×32源/128×64显示）+原实时环形频谱/M3，P/G/M移到底部，未删减Song01的84个音符。整机SPI/SDRAM/PCM/local、压力/暂停/Replay/双曲回归及routed通过：13151 LUT/5006 REG/28 BRAM/4 DSP，setup+0.116ns、hold+0.003ns、TNS0。新媒体在LBA81920；本轮未写卡/下载/板测，V03备份保留。[交付与恢复](M5_混合动态视觉补丁_2026-10-04.md)。本轮按授权精确提交并推送，Git以发布目录git-revision.json核收。下方旧入口保留历史状态。

# 新对话交接 当前入口

**2026-10-04 转场最新入口**：先读 [主线转场交接 · V03](主线转场交接_2026-10-04_V03.md)。当前本地14号V03已修复黑背景与SELECT KEY3欣赏入口，routed setup +0.213ns、hold +0.011ns、TNS0，完整并发媒体回归通过。负责人反馈“好的，看起来还行”，属于总体实板观感认可，尚未逐项记录长测。最新主题/欣赏/V03成果仍未提交，GitHub main仍为8dac63f；转移电脑必须携带本地工作区与资源/TF备份，不能只clone远端。下文是历史状态。

**2026-10-03 最新接续**：TF→SDRAM→HDMI图片、声音及菜单生命周期已由用户在旧媒体版确认；50 MHz时序修正版反馈表现一致。当前板级源码已纳入50 MHz/+8 ns修正，并生成四键慢速练习候选（2/4/6/8秒单音符、±300 ms命中窗口，KEY1～4打四轨，SW1复位、SW2暂停）。用户已实测确认新版GOOD/PERFECT判定反馈、暂停与复位正确，当前反馈采用色块；结算以三类计数条表示，暂无判定文字和具体数字。内部routed setup +0.784 ns、hold +0.011 ns，帧缓存/练习行为/A2/S3回归通过，外部I/O及新S4长测未正式验收。TF卡不用重写，未写Flash或提交Git。位流、操作与证据见 [板级冒烟记录](../projects/rhythm_game_m2_virtual/tests/2026-09-23-board-smoke-prep.md#2026-10-0350-mhz-时序修正与四键慢速练习)。下方旧状态按日期保留。


**2026年10月2日 首次实板自检通过**：用户以PROGRAM_SRAM/5MHz下载时序通过的数码管自检位流，TD日志显示Downloading succeeded；SW6上推后，用户确认正面左起第三位至最右位依次显示0～5并循环，每次一位亮、约半秒移位。下载与时钟/显示自检通过；KEY1短按后回到起始位置0也已由用户确认，未写Flash，TF/SDRAM/HDMI/音频与完整游戏尚未板测。详见projects/rhythm_game_m2_virtual/tests/2026-09-23-board-selftest.md的10月2日追加记录。


**2026年10月2日 接续复核通过**：用户关闭内存完整性并重启后，Win32_DeviceGuard的SecurityServicesRunning为{0}（HVCI未运行）；下载器为Anlogic usb cable v0.1，服务CYUSB、INF oem98.inf、错误码0，CYUSB服务Running。TD命令行list_cable实际输出0:EG4S20BG256，已识别下载器及目标器件。第一步驱动绑定与正常加载验证通过；尚未执行自检下载、写Flash或板测。此前绑定后代码52的安装日志仍保留。复核记录：E:/FPGA_Sim/handoff_20261002/cyusb_verified_20261002.txt。


## 2026年10月2日 板卡已到手与全项目交接

**先读 [项目全量交接](项目全量交接_2026-10-02.md)。用户已买到原HX4S20C赛题板并接电脑，不再迁移FA303。** 本轮命令行确认`USB-JTAG-Cable / VID_0547&PID_1002`错误码0，但实际服务为WINUSB，TD BitWizard的`list_cable`为空，尚未确认FPGA识别或下载成功。下一步先处理正确TD驱动绑定，再用已有时序通过的数码管自检bit验证实板；不写Flash。

当前A2的24个证据文件与57个运行输入核收一致，历史S4/FIFO证据完好但旧输入不同（退出2）；全设计WNS仍−6.699ns，当前A2整机长测曾中止。39项带状态媒体冒烟输入、两份下载包bit哈希一致，但媒体位流仍是TIMING_FAIL排障版。全部代码、官样、运行路径、目标、未完成项和Git状态见全量交接；本轮未重跑仿真、改驱动、下载、提交或推送。

钢琴支线应看`projects/FPGA-Piano25/Acompact_v007`及9月30日v007说明，当前是五块57×96mm板、40位HC165链；不能照下方旧v003机械或旧扫描做新集成。下方均为历史交接，保留追溯，不覆盖本节的板卡主线。

## 历史交接 2026年9月28日 自制25键钢琴键盘

> **2026-09-30替代板试验更新**：HX4S20C暂难购得，用户提供FA303/EG4X20BG256资料包并授权TD转换试验。已完成原01闪灯仿真、TD 6.2实现及测试bit；现有游戏场景也已在EG4X20完成诊断实现，4885 LUT/22 DSP，当前约束下setup/hold通过。没有迁移外接16位SDRAM或HDMI，没有板测、下载或Git提交；正式平台仍未切换。下一步看 [FA303资料审查与转换报告](FA303替代板资料审查与TD转换_2026-09-30.md)，先补SDRAM控制器/刷新适配并确定HDMI扩展。下方键盘停点仍保留，不能混入本轮板卡试验。

## 最新接续入口：用户换对话继续PCB设计

用户已要求本轮收尾并写交接，下一对话继续适配25键机构的PCB；本轮未继续PCB写操作、下单或Git提交。请先读 [25键钢琴PCB专门交接](25键钢琴_PCB设计交接_2026-09-28.md)，内含可直接复制的接续提示词、已有空草稿UUID、MCP只读连接流程、机械外形/孔位合同、电气候选接口与未锁定项。v003机械数字验收已完成，不重复重建；先核嘉立创当前连接、已有草稿及可能的原生对话框，不重复新建工程。下方同日旧停点仅作历史。

**先读本节，再读下方历史记录。当前工作是键盘机械与 PCB 扩展，不是重跑 FPGA 整机长测。** 用户要求简单装配、选好弹簧、自行验证，并把打印预算压低；本轮未提交或推送 Git。

## 2026-09-28 最新完成状态

- **v003完整25键已完成CAD/制造交换验收**：工作目录 `E:/FPGA_CAD/Piano25_v003`，正式归档 `projects/FPGA-Piano25/v003/cad/`。247组件原生总装与STEP；初始/最终静止均0干涉，30项原生动作姿态均0意外干涉，21种闭合且单连通STL、21原点核对、15复用SHA、5键型各501次连续计算通过。详见 `projects/FPGA-Piano25/v003/tests/2026-09-28-full25-verification.md`；状态仍为 `PASS_CAD_AND_CALCULATION_ONLY`，不是实物/触点/电子键盘验收。
- **制造与预算**：9种STL共35打印件，已有 `Piano25_v003_制造询价包.zip`，含数量、建议方向、物料、木板A3 1:1孔位与重量CSV。木底板350×212×6mm直接承力；钢轴D3×329.5mm、25只OD6/L20弹簧另购；木板固定M3×12、压条M3×16、PCB候选M3×6。用户没有打印机，**不再要求先试打三键再继续建模**；可以一次询完整加工，但未保证首件零返工，也未下单。
- **重量证据**：实心PETG等效1081.9g，比v002少425.8g（28.2%）。本机Bambu Studio02.08.02.61/A1/.4喷嘴/.2层高/4墙/5顶底的实际CLI参考切片为723.27g：PLA琴键20%填充392.98g，PETG HF底架/压条25%填充330.29g；含单件支撑/裙边、9种无警告，完整配置/3mf/G-code/result.json在 `v003/cad/slice_reference/`。按用户100元/kg仅重量折算72.3元，五金/弹簧/木板/运费等另计，整套≤100元未成立；键床含上述物料粗估1.1～1.3kg，不含FPGA。不能向商家发本机A1 G-code直接打印。
- **软件当前状态**：默认设置会话PID22152完成全部工作，保持一个总装，无.NET警告；Rx窗口保留。小圆AddToDB与全键批量变换重复枚举开销已独立修正，严格保留逐件矩阵读回。原始构建日志含120秒超时，不算运动成功；新成功证据是 `full25-motion-mcp-log.json`、30项检查JSON和最终静止JSON。无需重建/再重跑未改几何；原.NET启动根因与永久恢复仍未锁定，勿重启这个可用会话去赌原配置。
- **下一步边界**：实物打印/摩擦/弹簧批次/木板平整度待验收；PCB/双触点/FPGA扫描尚未完成，PCB只是五块60×50带槽包络。当前交付为完整机械制造候选包，不是通电即用键盘。不自动提交；保留 `rhythm_game_m2_virtual` 其它聊天修改。
- **用户追加的MCP接续纪律**：先收尾本轮；25键PCB作为后续独立扩展。使用已配置 `easyeda-mcp-pro`，每次接续先只读 `easyeda_health_check`、`easyeda_bridge_status`；桥未连接先核端口归属，不能盲开第二实例/改其它聊天端口。本轮实测health=ok、runtime/extension1.0.1、无版本/注册表不匹配，bridge.connected=true、active_port49620；127.0.0.1:49620由PID7268的node.exe监听，运行 `E:/AI_codex_workspace/AI_CAD/MCP/easyeda-mcp-pro-runtime/node_modules/easyeda-mcp-pro/dist/index.js`，与 `C:/Users/sanduo/.codex/config.toml` 一致，未改配置或终止任何MCP。此前在用户授权开始PCB时新建空草稿 `FPGA-Piano25-Scan-v001`（UUID `1447f17a273241109956b25caca2e4a9`）；DMT_Board.createBoard空参调用15秒超时，读回树data=[]，没有重试、放元件或覆盖其它工程。后续应核对该草稿和API是否弹出原生对话框，不能重复创建工程，也不能声称已有PCB/ERC/DRC/Gerber。

## 同日软件故障与续跑阶段（历史，已由上方完成状态取代）

- **同日继续诊断：已恢复可用会话（取代下方“Rx未出现”停点）**：用户重新授权继续，Rx 2026正常可操作。清除本轮无窗口残留PID 26564后，用Rx“对默认设置绕过SOLIDWORKS设置”启动，仅下一会话生效；PID 22152无.NET警告，UI新建零件、MCP矩形拉伸通过。原MCP小圆在此无警告会话仍失败，已确认是独立问题：`add_disc`创建圆时临时 `AddToDB=True` 并finally恢复原值后，D3×12圆柱体积84.8230016469 mm³、原点包围盒、完全定义及重建均通过。脚本结束后主窗口与实体仍在；实际源代码/隔离环境均已同步。详见 `projects/FPGA-Piano25/v003/tests/2026-09-28-solidworks-recovery.md`。
- **环境限制更新**：没有重装、清理或永久重置配置；保留当前默认设置会话与Rx窗口。具体.NET启动异常组件尚未锁定，清残留和默认设置是组合测试，不能断言某插件损坏或.NET永久修好。Rx待重启提示不代表.NET更新故障：两种Windows servicing重启标志均不存在，所见待重命名项不是.NET/SolidWorks。v003全25键装配和正式打印包仍未完成；可在当前可用会话继续构建。
- **同日环境复试更新（优先读）**：用户授权尝试操作，并确认点 .NET 弹窗“确定”后 SolidWorks 关闭。已用 computer-use 实际确认多次；小型 `add_disc` 复试仍失败，最终自动测试已停止，未恢复完整25键构建。仅结束了无可见窗口、项目产物已归档的本轮残留 PID 27172、2936；未动其它软件。连接适配器补加 `sw.UserControl=True`（源代码和隔离环境安装副本同步），状态返回实测 `user_control=true`，但弹窗/退出仍存在，**这不是已修好 .NET 的证据**。
- 本地 `C:/Users/sanduo/AppData/Local/SOLIDWORKS/CXPA/20260928225331_34.1.1.0011.zip` 只有 `SolidWorksPerformance.log`（5180字节），记录 `DOTNETV4RELEASE=533509`，没有具体异常模块/堆栈；未上传。WER 中所见 `Critical_SLDWORKS.exe_*` 是7月3日旧报告，不是本次证据。实际启动 `C:/Program Files/Common Files/SOLIDWORKS Shared/2026/sldrx/sldrx.exe` 也未暴露可操作窗口，因而未执行安全模式、清理、系统修复或安装。后续需要先解决软件环境；不能继续将“点确定后可正常工作”作为假设。
- **同日后续 v003 停点（优先于下方三键试打建议）**：用户要求直接做完整 25 键可外包加工的一版，因没有打印机，不希望依赖多轮试打。已编写 `projects/FPGA-Piano25/v003/tools/build_full25.py`，工作目录 `E:/FPGA_CAD/Piano25_v003`；三个木板承力轻量底架、350×212×6 mm 木板与 329.5 mm 金属轴的原生/STEP/STL 已生成，五件原点包围盒核对通过。底架删除底部 4 mm，保留并开窗的 2 mm 定位皮，木板顶面装配 Z=4，关键机构高度沿用 v002。尚未完成全25键装配、运动检查、重量报告和正式打印包，不能直接标为可下单。
- **v003 环境故障**：创建 `bolt_m3x12_envelope` 的 `add_disc` 返回 `CreateCircleByRadius returned nothing`，建模脚本已退出；UI 当时有“没能装入 Microsoft .NET Framework”模态弹窗。随后 SolidWorks 可见窗口消失，但主进程仍存在；computer-use 点击/刷新返回 `no screenshot targets found`，未再输入。只读注册表检出 `Release=533509, Install=1`，按微软文档是 .NET Framework 4.8.1，不能推断“没装 .NET”。未修复系统、重装软件、终止 SolidWorks 或提交 Git。后续先确认用户当前窗口/会话，诊断运行时/插件加载异常，再从已成功零件续跑；不要因弹窗重做或覆盖 v002。
- v002 已归档至 `projects/FPGA-Piano25/v002/cad/`：87 个文件、约 12.1 MB，包括 22 个原生零件、2 个总装、STEP/STL、检查 JSON、DXF/BOM、Blender 和两张渲染。`frame_wip` 及恢复备份未混入正式打印包。
- 静止、9 个五键运动姿态、5 个模块接缝/硬件姿态通过，全部 `unexpected_count=0`。原固定 5 对误报是弹簧包络/上垫片停放到同一坐标，已改成分散停放。键/软止挡的微小接触体积保留为柔性压缩证据，不是全部忽略。
- 22 件闭合 STL 与原生 SolidWorks 包围盒原点全部通过；`mechanism-verification.json` 为 `PASS_CAD_AND_CALCULATION_ONLY`。详见 `projects/FPGA-Piano25/v002/tests/2026-09-28-cad-verification.md`。
- SolidWorks MCP 已增加 `close_inactive_documents`，每次干涉检查后保留总装、关闭引用零件文档。还修正了冷启动后备用 COM 连接使用不存在 `CLSIDFromProgID` 的问题。最终实测：1 个 SolidWorks 进程、1 个 `trial5_mechanism.SLDASM` 窗口、约 688.6 MB。
- 当前 25 键正式打印件实心 PETG 上限 1507.7 g，常用 FDM 切片先估 0.8～1.1 kg。按用户提供的 100 元/kg 口径，单打印已约 80～110 元，不能直接打全套。先做 C/C♯/D 三键试打；若继续降本，建立让 6～8 mm 胶合板直接承力、删去 `frame_*` 6 mm 打印底面的轻量版，预估可少打 0.25～0.45 kg，但尚未建模/验证。
- 下一步不应再重跑未改几何的 CAD；优先选择：（1）按当前 v002 打三键并实测，或（2）先做木底板直接承力的轻量几何版。触点方案、完整 25 键机构和 PCB 电路仍另行验收。

## 需求与现有材料

- 自制 **25 键（15 白、10 黑）**，不拆用户的 XY-339；扫描/力度测速后续在 FPGA 内完成，不加外部处理器。
- 机械 v002：66 mm 分块底座、3 mm 金属轴下方连续 V 槽支撑、琴键底面开放轴槽，放入后盖压条；每段压条两颗 M3 螺钉、后插防转螺母。先做 C/C♯/D 三键实物试装，五键 CAD 用于同段核查。
- 候选弹簧 **OD6、自由长20 mm、刚度0.49 N/mm，UF6-20 等效**；黑白键用同一种，白键另加两片0.5 mm平垫。未采购、未测实物手感/寿命，不保证重锤触感。
- PCB 候选为五块相同 **60×50 mm** 无源扫描板，5行×10列、15路候选GPIO。四轮免费打样按需使用；没有原理图/布线/Gerber。板后缘两个6.8×12.4 mm开口避开黑键止挡，不能恢复成完整矩形。v001的60×80 mm是历史布局。
- 阅读：[概念方案](钢琴键盘扩展_概念方案.md)、[PCB与打样](钢琴键盘扩展_PCB与打样安排.md)、[装配与弹簧](钢琴键盘扩展_装配与弹簧选型.md)、[v002工具与限制](../projects/FPGA-Piano25/v002/README.md)。

## 历史停点（已由上方最新状态取代）

原生模型工作目录 **`E:/FPGA_CAD/Piano25_v002`**，脚本在 `projects/FPGA-Piano25/v002/tools/`。已有19种零件、五键装配 `trial5_mechanism.SLDASM` 和 STEP。静止装配检查为零干涉；最初 PCB/底座两处干涉已修正，DXF同步更新。v001布局及展示已归档；v002最终模型、验证与渲染**尚未归档**，`v002/cad/`尚不存在。

`mechanism-mcp-log.json` 保留静止+9次运动检查，计数为 `0,5,10,8,7,6,6,6,6,6`；**不算通过**。先查检查工装，别马上大改机构：

1. 脚本把弹簧包络和上端平垫同时搬到 Z=-100，导致它们彼此重叠；每个姿态固定出现5对误报，应隔离到不同位置或明确排除这些刚性占位件。
2. 其它报告主要是键与软止挡的微小穿入（全按下时白键约0.0002 mm³、黑键约0.0196 mm³）；需核实旋转后的接触位置和软垫压缩模型，不能把所有干涉一概忽略。
3. 用户清理要求期间已停止自动检查，最后停在恢复姿态的 `set_component_transform`。`motion-native-checks.json`、`seam-native-checks.json`、`stl-origin-checks.json`、`mechanism-verification.json`和v002渲染图均**尚未生成**。

停止前保存了零件，运动状态备份在 `recovery/paused-20260928-215407/`，较早清理备份在 `recovery/cleanup-20260928-214729/`。随后重启 SolidWorks，重新打开磁盘上的静止装配；不要将运动状态备份当成最终可打印装配。

## 工具与接续纪律

本机 SolidWorks 2026 SP1.1；已实际调用的 MCP 是 `E:/FPGA_CAD/tools/SolidWorks-MCP-hjbaard`，隔离环境 `.venv`，stdio服务器 `.venv/Scripts/solidworks-mcp.exe`。没有改全局MCP设置；连接后备与STL保持原点补丁见v002 `tools/solidworks-mcp-local.patch`。前几件STL仍可能带旧版导出平移，须运行 `reexport_verify_origins.py` 后再做尺寸/重心验证和渲染。`frame_wip.SLDPRT`是中途恢复件，不纳入最终打印包；`--resume`只适用于尺寸不变的续跑。

**清理后实测：1个SolidWorks主进程、1个可见装配窗口，约700 MB；本轮CAD自动检查进程已停止。** 干涉检查会把引用的零件重新打开成可见窗口，曾涨到2.4 GB。继续前先修窗口管理，检查后关闭/隐藏已保存的独立零件，仅留当前装配；CAD重活串行，不反复启动实例。不要清空用户其它项目的Blender场景、终止其它对话的MCP进程。

接续顺序：**先修检查工装与窗口管理 → 运动/模块接缝复核 → STL原点、弹簧/间隙计算 → 独立后台Blender渲染 → 归档v002证据与更新文档**。这轮无需TD/ModelSim或S4长测；三键实物试装、触点方案、完整25键机构和PCB电路另行验收。用户未要求提交，勿自动commit/push；现有 `rhythm_game_m2_virtual` 板级准备文件有未提交修改与新增文件，均需保留，不混入键盘提交。

---

## 历史交接｜2026-09-22 S4仿真完成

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
