# FPGA 四键节奏音游平台

全国大学生嵌入式芯片与系统设计竞赛 2026 · FPGA 创新设计赛道 · 安路科技。基于 **HX4S20C / EG4S20BG256**，通过 HDMI 实时合成节奏游戏画面，支持 PC 编谱、MIDI 导入、UART 载谱和 TF 曲库。

**先读 [队友交接：从 GitHub 开始](docs/队友交接_从GitHub开始.md)。** 环境、外部依赖、正式功能基线与板测边界统一从该入口查阅。

**2026-10-25：[当前交接与下载](docs/交接补全_2026-10-25.md)。** 已补齐单板钢琴候选源码/测试bit/证据，以及队友的AI素材工具链。[人话教程](docs/队友入门_人读精简版.md) · [AI指导版](docs/队友入门_AI-Agent指导版.md) · [附件下载](https://github.com/riverzjc1/FPGA_mission1/releases/tag/handoff-20261025)。

## 功能与核收状态

正式 FPGA 功能基线为 **23 号**，Git `da3dac13dab72f09e45a64401171e1aa2ba8349a`，已核收 20 首 TF 曲库、PC 编谱、CRC 双 bank 保护、Manual / Live Auto、PLAY / LISTEN、Pause / Result / Replay 及 Visual Event。

该基线 routed：15781 LUT（80.52%）、8805 FF、63/64 BRAM9K、5 DSP；setup +0.411 ns、hold +0.030 ns、TNS=0。详见 [23 号核收与证据](projects/rhythm_game_m2_virtual/tests/2026-10-05-visual-event-review.md)。

[Song02 视觉候选](docs/Song02_OP候选板测_2026-10-07.md)、[单板Piano候选](docs/M6.5_BRAM32K钢琴候选_2026-10-13.md)和 [Piano25打印与装配](projects/FPGA-Piano25/README.md)分别记录后续工作。钢琴已有GUIDE/PRACTICE、扫描、判定和单页谱面实现，使用2块BRAM32K；仿真及routed STA通过，LUT91.97%，尚待实板核收。候选源码在独立附件，正式基线保持23号。

## 开发环境

| 项目 | 实际使用 |
|---|---|
| 板卡 / 器件 | HX4S20C / Anlogic EG4S20BG256 |
| EDA | Anlogic TD 6.2.168.116（安装包标为 6.2.1 Engineer） |
| 仿真 | ModelSim 10.4、TD EG4 仿真库、官样 HDL / SDRAM 参考模型 |
| PC 工具 | Python 3.12、Windows PowerShell；依赖见现有 requirements |
| RTL / 约束 | Verilog / SystemVerilog；安路 `.adc` 引脚约束、`.sdc` 时序约束 |
| 显示 / 音频 | 正式基线 640×480 HDMI；48 kHz 音频经 HDMI 输出 |

本工程使用安路 TD。工程创建、源文件收集、仿真和实现复用现有 PowerShell / Tcl 脚本。**TD / ModelSim 的运行目录与依赖路径须为英文、无空格路径**。

## 目录

```text
README.md                          GitHub 首页与操作入口
AGENTS.md                          项目事实、RTL 与协作纪律
docs/                              核心方案、交接、接口与核收文档
projects/
  rhythm_game_m2_virtual/           当前 FPGA 主工程
    src/hdl/                       游戏、媒体、渲染与 CDC RTL
    src/board/                     板级顶层、ADC/SDC、ROM 初始化输入
    src/sim/                       Testbench 与 ModelSim .do 脚本
    scripts/                       环境、媒体处理、仿真与 TD 构建入口
    tools/m6_chart/                 编谱、MIDI、UART / TF 曲包工具
    assets/                        当前源码依赖的图像、音频、谱面、ROM 数据
    tests/                         核收记录、摘要、哈希与资源/时序证据
  rhythm_game_mvp/                  早期游戏模块，部分仍被主工程引用
  official_example_validation/      官样验证与回归入口
  audio_visualizer_prototype/       早期音频验证，部分仍被主工程引用
  FPGA-Keypad/                      四键控制器 CAD / PCB 与交付资料
  FPGA-Piano25/                     25 键钢琴 CAD / PCB、打印与装配资料
```

保留 `projects/` 下的兄弟目录：构建脚本会复用其中的源文件。运行结果写入独立 `RunRoot`，无需提交生成的 TD 工程、缓存或 bit。

## 从 clone 开始

这是私有队内仓库，需要有访问权限的 GitHub 账号。在 PowerShell 中执行：

```powershell
git clone https://github.com/riverzjc1/FPGA_mission1.git E:/FPGA_Workspace/FPGA_mission1
Set-Location E:/FPGA_Workspace/FPGA_mission1
& ./projects/rhythm_game_m2_virtual/scripts/setup_team_environment.ps1
```

最后一条只检查环境。先按 [安装与依赖说明](docs/队友交接_从GitHub开始.md)安装工具、准备官样和媒体，再按 [分步复现](docs/23号_媒体依赖与分步复现.md)设置本机路径。TD 安装包、完整 routed 数据库和大媒体包在已有 GitHub Release 中，均不作为构建缓存放进源码树。

配置 PC 依赖并运行 PC 工具检查：

```powershell
& ./projects/rhythm_game_m2_virtual/scripts/setup_team_environment.ps1 -ConfigurePc -RunPcTests
```

需要换路径时传入 `-VenvRoot`、`-TdRoot`、`-ModelSim`、`-OfficialHdl`、`-SdramModel`、`-SongPack`，完整示例见上述分步复现文档。

## 仿真、构建与烧录

依赖齐全后，现有入口如下；每次使用新的英文 `RunRoot`：

```powershell
# RTL / 真实媒体回归
& ./projects/rhythm_game_m2_virtual/scripts/run_m6_regression.ps1 -VisualEvents -RunRoot E:/FPGA_Runs/review_sim_01

# 收集源码和约束、生成 TD 工程/Tcl、接线展开、综合/P&R、最终 STA
& ./projects/rhythm_game_m2_virtual/scripts/run_board_smoke.ps1 -M6TfTiming -RunRoot E:/FPGA_Runs/review_impl_01
```

上述实现入口会生成 `td_project/board_smoke.prj` 和 `td_project/run.tcl`，不直接烧录。仿真、最终 setup/hold/TNS 与资源检查通过后，按 [候选 bit 生成与实板核收](docs/23号_媒体依赖与分步复现.md#6-生成候选bit)操作。源码与运行证据须匹配，脚本退出成功不能代替板测。

## Git 协作与产物

采用现有 **`main` 单主干 + 按需短期 `feature/*`** 协作方式，小步提交，提交信息采用 `feat: 新增……`、`fix: 修复……`、`sim: 验证……`、`docs: 更新……` 等明确中文说明。验证通过的版本可由负责人安排 tag / Release。

源码、约束、脚本、必要 ROM / 媒体输入、CAD / PCB可编辑文件和核收摘要进入Git；新候选的bit、数据库和原始日志随Release附件归档，历史证据按其固定提交查看。[当前交接](docs/交接补全_2026-10-25.md)列出了各版本与下载入口。

按实际文件精确暂存，提交前检查差异；Agent 的 commit / push 由当前任务中的明确授权决定。当前仓库未声明开源许可证，官方 IP 与第三方素材按各自原有授权使用。
