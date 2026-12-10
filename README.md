# EG4S20 FPGA 多媒体音游与钢琴

基于安路 **HX4S20C / EG4S20BG256** 的比赛作品：四键下落式音游、HDMI 音画输出、PC 编谱与 TF 曲库，以及 25 键钢琴外设。

参加 2026 年全国大学生嵌入式芯片与系统设计竞赛 FPGA 创新设计赛道，获得全国三等奖。感谢安路和队友们的支持。这里保留我们实际提交使用的一套工程，希望能给后来做类似项目的人一些参考。

![作品实物](docs/images/system.jpg)

## 从哪里开始

- **想了解作品：** [技术报告](docs/technical-report.pdf)、[硬件接线与操作](docs/hardware.md)。
- **想跑起来或重新构建：** [复现指南](docs/reproduce.md)。固件和 TF 数据下载 [repro-20261210](https://github.com/riverzjc1/EG4S20_FPGA_project/releases/tag/repro-20261210)。
- **想改谱面：** [PC 工具说明](projects/rhythm_game_m2_virtual/tools/m6_chart/README.md)。
- **想制作外设：** [四键盒](projects/FPGA-Keypad/README.md)、[25 键钢琴](projects/FPGA-Piano25/README.md)。

## 有哪些内容

| 路径 | 内容 |
| --- | --- |
| `projects/rhythm_game_m2_virtual/project/` | 最终提交的 TD 工程、RTL、约束、ROM 和构建脚本 |
| `projects/rhythm_game_m2_virtual/tools/` | CSV/MIDI 编谱、串口载谱、TF 曲包和素材工具 |
| `projects/rhythm_game_m2_virtual/tf_card/` | 固定扇区 TF 镜像制作与写卡工具 |
| `projects/rhythm_game_m2_virtual/validation/` | 仿真入口、13 个测试平台、SDRAM 模型 |
| `projects/rhythm_game_m2_virtual/tests/` | 最终提交版本的资源与时序报告 |
| `projects/FPGA-Keypad/`、`projects/FPGA-Piano25/` | PCB 源文件、Gerber、结构源文件、STEP 和打印文件 |
| `docs/` | 复现说明、接线图与技术报告 |

当前源码以 **2026-11-10 提交包**为基线，包含钢琴功能。早期原型、重复备份、过程日志、视频和大型媒体载荷已从当前目录移出；旧 Git 历史仍保留；有价值的源码阶段和设计记录另放在[精选历史仓库](https://github.com/riverzjc1/EG4S20_FPGA_history)。不要用早期 Release 的 TF 数据混配这次固件。

最终提交记录为 18,613 LUT、10,273 FF、60 BRAM9K、13 BRAM32K、9 DSP；setup +0.265 ns、hold +0.024 ns、TNS 0。它们是当时构建的记录，修改代码或更换工具后需重新检查。

复现依赖安路 TD 和部分厂商 IP，主要在 Windows 环境使用。已尽量补齐入口与输入文件，但没有在全新电脑上完成一轮独立的烧录验收。[第三方来源与使用说明](docs/third-party.md)列出相关素材和工具边界。
