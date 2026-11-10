> 2026 年 11 月 10 日，初赛提交材料已归档。当前的作品名称、提交版本和复现入口见[文档导航](README.md#初赛归档)。以下记录保留各阶段的工程状态。

# 队友与 AI agent：从 GitHub 开始

## 2026-10-25 当前交接

先看[当前交接与下载](交接补全_2026-10-25.md)：23号仍是正式功能基线；10月13日已有单板Piano候选，GUIDE/PRACTICE、25键扫描和判定完成所列仿真及routed STA，尚待实板核收。候选使用2块BRAM32K、18026 LUT（91.97%），setup +0.312ns、hold +0.021ns、TNS0。

[本次附件](https://github.com/riverzjc1/FPGA_mission1/releases/tag/handoff-20261025)补齐钢琴源码/曲包/证据/测试bit和云端素材工具链；队友可读[人话教程](队友入门_人读精简版.md)或[AI指导版](队友入门_AI-Agent指导版.md)。下文10月5日的“Piano尚未实现”属于当日记录。

## 2026-10-19 钢琴打印与装配

当前使用 **M0五键试装v05＋整琴补打v06**。先看 [Piano25统一入口](../projects/FPGA-Piano25/README.md) 和 [打印、装配与接线](钢琴打印与装配_2026-10-19.md)。[最小包](../projects/FPGA-Piano25/delivery/Piano25_Complete_Module_20261019.zip)一盘4个黑色结构件，复用已有三白两黑；M0通过后使用 [整琴补打包](../projects/FPGA-Piano25/delivery/Piano25_Full_Remaining_v06_20261019.zip)，一个3MF分6盘44件，已扣除已有件。

[给接手AI的文本](../projects/FPGA-Piano25/redesign_20261017/01_给接手AI.txt) 已更新；AI自行检查工具与目录，再协助试装。当前模型、切片及检查记录随仓库同步，无需HTML预览。旧v007/v008机构、10月17日输入快照和修复前01/02打印包仅供追溯，不作为本轮打印入口。

已检查结构连通、行程、装配路径、切片悬空和支撑出口；实物配合、PETG支撑拆除、回弹及电气触发仍待验收。本次仅同步钢琴机械资料，不改变下方正式FPGA功能基线。

更新：2026-10-05。**当前正式功能基线为23号，Git `da3dac13dab72f09e45a64401171e1aa2ba8349a`。** 后续环境与文档提交不改变该位流。旧版记录仅供追溯，不代表当前状态。

## 2026-10-07 Song02 视觉候选

新增 [Song02 青春冒险 OP 候选](Song02_OP候选板测_2026-10-07.md)，原生640×480静帧剪辑及专属PLAY叠加，原Song02音乐与226-note谱面保留。TF和Flash已写入并校验，负责人初步反馈“还行”；关键回归及routed STA通过，完整媒体长测按要求后置，尚非正式核收版。LUT16399（83.67%）、BRAM64/64、setup +0.326ns、hold +0.023ns、TNS0。

[候选素材／bit／预览／证据附件](https://github.com/riverzjc1/FPGA_mission1/releases/tag/song02-op-candidate-20261007)。23号正式基线仍保留；视觉迭代先审阅候选，再决定完整验收。Piano尚未实现。

## 先读这几份

1. 根目录 [AGENTS.md](../AGENTS.md)：工程与提交纪律。
2. [23号网页核收入口](../projects/rhythm_game_m2_virtual/tests/2026-10-05-visual-event-review.md)：代码、测试日志、面积、STA、bit与实板反馈。
3. [Visual Event设计与核收](M6_Visual_Event_设计与核收.md)、[PC工具](../projects/rhythm_game_m2_virtual/tools/m6_chart/README.md)。
4. [资源审计](FPGA_RESOURCE_AUDIT.md)、[Piano接口与实施顺序](M6.5_Piano_接口审查与实施顺序.md)。

已通过：20曲TF目录、CSV/MIDI编谱与曲包工具、CRC双bank提交/回退、Manual/Live Auto、Pause、Result、Replay、独立LISTEN；Song05演出脚本和旧四曲已实板核收。独立CUSTOM与SELECT音符数量已隐藏，底层接口仍保留。

**尚未完成：Piano实板核收；演出美术质量改进；Song05完整100秒HDMI自动长测。** Piano独立候选见上方当前交接。用户认可23号功能，但认为特效观感不达预期，暂缓美术修改。

最终routed：15781 LUT（80.52%）、8805 FF、63/64 BRAM9K、5 DSP；setup +0.411ns、hold +0.030ns、TNS=0。Piano资源余量有限，超过85%先按现有资源审计流程处理，不直接删功能。

## 安装和配置

TD安装程序放在[队内开发环境 Release](https://github.com/riverzjc1/FPGA_mission1/releases/tag/team-tools-20261005)，不进入Git源码历史。仓库为私有，队友需要登录有访问权限的GitHub账号；AI agent下载附件也需要相应认证。

- 文件：`TD_6.2.1_Engineer_168116.exe`，1953420136字节，产品版本6.2.168.116。
- SHA256：`7bdd16fccd0b4693f842a25c3f991a0ae103e1063bd4e1e101289740f4c6c925`。
- 来源：负责人电脑内HX4S20_Contest_202606_v1资料包的原始安装程序；未修改，未附本机授权文件。
- 手工运行安装程序，阅读安装许可，安装至英文无空格路径，例如 `E:/Anlogic/TD_6.2.1_Engineer_6.2.168.116`。按厂商说明取得有效授权；本机授权能用不代表换电脑自动有效。
- 其他工具由负责人发群。TD不等于ModelSim：本项目实际验证使用ModelSim 10.4、Python 3.12、Windows PowerShell，以及板卡官样/SDRAM参考模型。没有ModelSim仍可运行PC工具测试，但不能宣称RTL回归通过。
- 安路[官方FAQ](https://tech.anlogic.com/?cate=32&tp=1)说明了软件授权获取与手册入口。下载器驱动需要按实际设备安装；本板既有核验使用CYUSB。环境脚本不替人接受许可，不自动改驱动或系统安全设置。

先安装Python，再在仓库根运行以下命令。脚本只创建PC工具虚拟环境、安装现有requirements、检查依赖并按需运行PC测试，不写TF或Flash。

```powershell
& ./projects/rhythm_game_m2_virtual/scripts/setup_team_environment.ps1 -ConfigurePc -RunPcTests
```

如本机路径不同，可通过脚本参数指定 `-Python`、`-VenvRoot`、`-TdRoot`、`-ModelSim`、`-OfficialHdl`、`-SdramModel`、`-SongPack`。直接运行脚本、不加开关时仅检查环境。报告里的“存在”不是授权或仿真验收结果。

## 媒体附件与外部安装依赖

| 依赖 | 当前原始位置 / 获取方式 | 用途 |
|---|---|---|
| TD 6.2.168.116 | 上述GitHub Release | 综合、P&R、bit生成、板卡下载 |
| ModelSim 10.4与有效授权 | `E:/modeltech64_10.4/win64/vsim.exe`；由队员自行安装 | RTL和媒体仿真 |
| HX4S20官样 HDL | [媒体与复现附件](https://github.com/riverzjc1/FPGA_mission1/releases/tag/media-repro-v23-20261005)的官样包；可解压到自选英文目录 | 官方控制器/HDMI核 |
| SDRAM参考模型 | 同一官样依赖附件中的 `vendor_reference/APUG011_v1_2/source_code/model/IS42s32200.v` | 真实SDRAM仿真 |
| 五曲媒体包 | 同一Release的 `song03-07-fpga-playable-pack-v02.zip`，另有Song05演出包 | 曲库与真媒体用例 |
| TF原始备份、完整routed数据库 | 完整routed源码/数据库与冻结64MiB媒体前缀已提供附件；完整原卡/旧bank备份仍在负责人本地 | 实卡恢复、数据库追溯；不是clone内容 |

当前M6完整回归入口已向子脚本传递Python、ModelSim、TD与官样/模型路径；默认仍保留原机E盘布局。其他历史脚本不代表已全部适配。按[媒体依赖与分步复现](23号_媒体依赖与分步复现.md)依次检查环境、PC、RTL、综合/P&R、STA、生成候选bit和烧录。TD/ModelSim运行目录必须为英文无空格路径，且每次回归使用新的RunRoot。

## 验证层级

- PC检查：上述配置脚本的 `-RunPcTests`，不需要板卡或TD。
- 已归档证据审查：网页核收入口里的日志、输入哈希、最终 `s4_pr.timing` / `s4_phy.ts`。原驱动失败与等价TB修正均已明示，不能改成“一次全绿”。
- 全量软件回归：`scripts/run_m6_regression.ps1 -VisualEvents -RunRoot <新英文路径>`，需官样、ModelSim、音乐包和脚本默认依赖齐全。
- 综合/P&R：`scripts/run_board_smoke.ps1 -M6TfTiming -RunRoot <新英文路径>`，可用 `-TdRoot -OfficialHdl -ModelSim`指定位置。
- 实板：必须有真实板卡并记录反馈，源码审查或仿真不能代替实板验收。TF是原始扇区格式，不要格式化，不要直接拖CSV进卡。

## 板卡四文档仍在

| 文档 | 作用 |
|---|---|
| [BOARD_SUMMARY.md](BOARD_SUMMARY.md) | 板卡规格、资料来源与证据 |
| [GPIO_INTERFACE.md](GPIO_INTERFACE.md) | 四键控制器接口与接线 |
| [MECHANICAL_REQUIREMENTS.md](MECHANICAL_REQUIREMENTS.md) | 机械需求及未知尺寸 |
| [MECH_DESIGN_BRIEF.md](MECH_DESIGN_BRIEF.md) | 给机械设计AI的摘要 |
| [OPEN_QUESTIONS.md](OPEN_QUESTIONS.md) | 额外的冲突与待确认记录 |

这些是板卡/四键控制器资料；25键钢琴键盘不能照搬四键接口，需另读Piano接口审查。`docs/FPGA-Keypad_接口资料/`还有归档副本；接续入口以本表根目录文档及更新的具体接口证据为准，UNKNOWN不得猜测填入。

## 给 AI agent 的接续提示

> 先读AGENTS.md、docs/队友交接_从GitHub开始.md和docs/交接补全_2026-10-25.md。正式基线为23号/da3dac13dab72f09e45a64401171e1aa2ba8349a；单板Piano已有独立候选附件，尚待实板核收。先选对版本、准备依赖，再做队员指定任务。保留音频、判定窗口、PLAY/LISTEN/Pause/Replay/Result、20曲目录和CRC双bank保护。复用现有工具链，按改动范围验证，TF/Flash和Git同步按当前任务授权执行。
