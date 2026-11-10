# 项目文档

[项目首页](../README.md) · [Notion 项目总览](https://app.notion.com/p/3e2da00c4b3a81468a4de373fb5a4636)

## 初赛归档

归档于 2026 年 11 月 10 日。原件保存在本机 `docs/初赛归档_2026-11-10/`，目录内的 `00_归档清单.md` 可以直接打开三份文件。

| 材料 | 归档文件 | 版本 |
| --- | --- | --- |
| 技术文档 | `01_技术文档_提交原件.pdf` | 提交原件，与《技术文档.pdf》一致 |
| 演示视频 | `02_演示视频_提交版_2分50秒.mp4` | 总结完善版，2 分 50 秒，H.264 |
| 代码包 | `03_代码包_提交精简版.rar` | 提交精简版，124.8 MB，319 个文件 |

三份文件的 SHA256 已与原件核对。

| 文件 | SHA256 |
| --- | --- |
| PDF | `937f5f71c4ef926645c07dd894e1b243e7bc76d674c8b764d72bb1660c542bd2` |
| MP4 | `069b62bc70928763bac6eb40cc638b9f2aff4b4ee9da6141a17549eb1f616677` |
| RAR | `a9472cd28cb0e235323865d234b7c870a2d8f5c522a588891a99889a725079d1` |

初赛冻结工程和板上资源以代码包内的版本为准。独立归档的 PDF 是提交报告原件。

## 工程与验证

| 用途 | 入口 |
| --- | --- |
| FPGA 工程与脚本 | [主工程](../projects/rhythm_game_m2_virtual/README.md) |
| PC 工具 | [编谱与曲库](../projects/rhythm_game_m2_virtual/tools/m6_chart/README.md) |
| 板卡与接口 | [板卡总览](BOARD_SUMMARY.md) · [GPIO 资料](GPIO_INTERFACE.md) |
| 外设工程 | [四键盒](../projects/FPGA-Keypad/README.md) · [25 键钢琴](../projects/FPGA-Piano25/README.md) |
| 配置环境和恢复早期版本 | [队友交接](队友交接_从GitHub开始.md) · [23 号分步复现](23号_媒体依赖与分步复现.md) |
| 研发记录 | [阶段总览](项目总览_当前口径.md) · [23 号测试记录](../projects/rhythm_game_m2_virtual/tests/2026-10-05-visual-event-review.md) · [历史交接附件](https://github.com/riverzjc1/FPGA_mission1/releases/tag/handoff-20261025) |

## 本机资料

| 位置 | 内容 |
| --- | --- |
| `docs/初赛归档_2026-11-10/` | 本次提交定稿与校验清单 |
| `docs/初赛提交_2026-11-01/`、`docs/初赛提交_2026-11-03/` | 历次报告、剪辑、代码包和上传过程资料 |
| `临时图片/` | 演示视频原始拍摄，剪辑工程从该路径读取 |
| `doc/refs/`、`FPGA比赛的资料合集，以及思考整理/` | 板卡原始资料、赛题与参考资料 |
| `本地归档/2026-11-10_初赛整理/` | 整理前的入口文档、Notion 备份与收纳的根目录运行日志 |

历史材料沿用原路径。GitHub 首页与 Notion 项目总览提供归档索引，提交原件集中保存在本机初赛归档。
