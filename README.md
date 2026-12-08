# 多模式音乐交互平台

基于安路 EG4S20 FPGA 的音乐欣赏、四键节奏游玩与钢琴演奏平台。系统使用 TF 卡保存音乐、谱面和图像，通过 SDRAM 缓冲媒体，经 HDMI 输出音视频。

2026 年 FPGA 创新设计赛道初赛已提交。技术文档、演示视频和最终代码包于 2026 年 11 月 10 日归档。[初赛归档](docs/README.md#初赛归档)

AI组织的git，没具体看，如果有人真想看的话会整理下。最后拿到了个国三，感谢安路。

## 从哪里开始

| 要查的内容 | 入口 |
| --- | --- |
| 初赛版本、校验值和本机文件位置 | [文档导航](docs/README.md) |
| FPGA 源码、约束、仿真和构建 | [主工程](projects/rhythm_game_m2_virtual/README.md) |
| PC 编谱、MIDI 导入、串口与 TF 更新 | [编谱工具](projects/rhythm_game_m2_virtual/tools/m6_chart/README.md) |
| PCB、外壳与装配 | [四键盒](projects/FPGA-Keypad/README.md) · [25 键钢琴](projects/FPGA-Piano25/README.md) |
| 环境配置与研发历程 | [队友交接](docs/队友交接_从GitHub开始.md) · [阶段记录](docs/项目总览_当前口径.md) |

## 复现初赛版本

解压最终代码包，先读 `00_阅读说明.txt`。包内有冻结的 TD 工程、位流、TF 素材与写卡工具、编谱工具、PCB 和结构件，版本对应关系见[初赛归档](docs/README.md#初赛归档)。

工程使用 HX4S20C / EG4S20BG256、Anlogic TD 6.2.168.116、ModelSim 10.4 和 Python 3.12。TD 与 ModelSim 在纯英文、无空格的路径下运行。团队仓库中的兄弟工程含共用模块，复现对应历史版本时按[环境与依赖说明](docs/23号_媒体依赖与分步复现.md)准备输入。

项目进度和历次交接集中在同一页。[Notion 项目总览](https://app.notion.com/p/3e2da00c4b3a81468a4de373fb5a4636)
