# 当前模型与检查文件

2026-10-19：M0 v05＋整琴v06。打印从 [项目入口](../README.md) 获取两份当前包；详细使用见 [装配交接](../../../docs/钢琴打印与装配_2026-10-19.md)。本目录用于继续建模和核查。

| 目录 / 文件 | 用途 |
| --- | --- |
| `cad-step/piano25_full_v06.step` | 当前整琴总装：M0 v05后挡＋M1–M4 v06后挡，含30只实焊微动壳体 |
| `cad-native/guided_rear_stop_v06.FCStd` | v06后挡可编辑源，新增两处一体连接柱 |
| `cad-step/` | 总装所用零件STEP；`guided_rear_stop_v03.step`仅作修复输入，含3个分离实体，不能直接打印 |
| `print_packet/` | 当前03、04两个已切片源3MF、STL和基准清单；打印直接用delivery中的中文命名工程 |
| `print_packet/profiles/` | 本轮切片使用的机器、PETG、工艺及排盘参数快照 |
| `complete_design.json` | v04总装布局输入，修复脚本按模块替换后挡并补全微动壳体；当前结果以v06 STEP和证据为准 |
| `evidence/` | 本轮几何、网格、切片、支撑和打包检查记录；记录中的本机绝对路径用于追溯 |
| `tools/` | 本轮修复、切片及打包脚本；只使用下述两个当前模式 |
| `ai_handoff/` | 可选CAD MCP已有源码和配置参考；给AI的当前任务在上一层TXT |
| `00_先读我.txt` / `01_给接手AI.txt` | 简短交接和可直接发给AI的任务 |

旧v04 SolidWorks总装没有同步为v06；本次不将其作为当前模型上传。旧网页、预览、任务快照与早期打印包不再作为入口。

## 需要重建时

打印现成3MF无需运行脚本。脚本在本机使用FreeCAD 1.1自带Python；另外需要numpy、shapely，切片需要可用的Bambu Studio CLI。代码会在本目录`build/`产生中间文件。队友按实际路径配置`BAMBU_STUDIO_EXE`，不照抄来源机器路径。

几何：先运行`tools/fix_m0_stop.py`生成M0后挡，再运行`tools/repair_full_structure.py`生成v06后挡和整琴STEP。两者读取同目录STEP和布局，不依赖旧v007可编辑源。

切片与打包使用同一个模式参数：`--complete-module`为M0 v05，`--full-repair`为整琴剩余v06。`complete_print_packet.py`先生成网格检查并切片，`audit_m0_slice.py --current-only`检查当前M0（保留旧版对照记录），`audit_m0_slice.py --full-repair`检查全部六盘；随后`check_m0_support_access.py`及其`--full-repair`模式检查支撑出口，再用`package_print_only.py`按对应模式打包。无模式运行已禁用，避免生成退役包。

`print_manifest.json`保留原始整套数量，供脚本读取；两个模式会应用修复及扣除已有件，**不能把该基准清单当作今天的打印数量**。本次上传和路径整理没有重新生成3MF、改变几何或发送打印。
