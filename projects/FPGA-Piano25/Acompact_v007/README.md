# Piano25 v007 试制交付

普通FDM打印公差修正版：五块同版57×96 mm PCB全部使用，HX4S20C接口保留。

先读 [装配、公差与五金](ASSEMBLY_zh.md) 和 [电气材料清单](ELECTRICAL_BOM_zh.md)。

- 原生静止总装：[SLDASM](cad-native/piano25_functional_v007_delivery.SLDASM)；按下总装：[SLDASM](cad-native/piano25_pressed_v007_delivery.SLDASM)。同目录零件不能拆开。
- 打印使用 `print_packet` 中已经定向的12类主体STL，共48件；先用 `calibration/print_packet` 的实际配合小样。
- `cad-step` 是STEP交换实体；`previews` 是实际SolidWorks导出STL的打印件预览。
- `pcb_reference` 为嘉立创现场检查后导出的Gerber、原始快照与检查证据。仅移除了重复板框，未改铜线。
- `evidence` 记录9种运动姿态、条件公差计算、原生依赖重开与16类切片结果。

数字设计已复查；实际开关、弹簧、打印尺寸、线束和回位寿命仍需小样与单模块实测。整套售价不等于耗材价。

复现工作副本：先运行 `tools/revise_native_v007.py`，再运行 `tools/revise_actuator_tip.py`、`tools/build_fit_coupons.py`、`tools/fix_rest_shelf_contact.py`、`tools/audit_functional_v007.py`、`tools/package_functional_refs.py`、`tools/finalize_collar_clearance.py`；原生工具依赖本机SolidWorks与已安装的Python COM绑定，历史输入v006保留。交付总装本身不依赖这些脚本或工作目录。
