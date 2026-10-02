# v002 CAD 与计算基线（2026-09-28）

结论：`PASS_CAD_AND_CALCULATION_ONLY`。这不是打印、实物手感、疲劳或 25 键整机验收。

- 静止五键总装：0 意外干涉。
- 五键运动：9 个姿态，全部 `unexpected_count=0`。刚性弹簧包络和上垫片按零件分散搬到模型外，不再彼此重叠。
- 软止挡：全按下时原生报告 5 个键/毛毡接触，白键约 0.0002 mm³、黑键约 0.0196 mm³。仅匹配的键/软垫且体积不超过 0.05 mm³ 可分类为柔性压缩接触，原始对与体积均保留在 JSON。
- 模块接缝/硬件：5 个姿态，全部 `unexpected_count=0`。
- STL：22 件闭合网格，22 件原生包围盒/STL 原点对比通过。`frame_wip` 不在正式清单。
- 连续计算：每种键 501 个行程采样；弹簧最坏压缩、导向、压条间隙、PCB 高度和自重回弹断言通过。
- 25 键正式打印件计数：4×`white_R` + 6×`white_LR` + 4×`white_L` + 1×`white_end` + 10×`black` + `frame_first` + 3×`frame_common` + `frame_last` + 5×`keeper`。实体体积 1187.2 cm³，实心 PETG 上限 1507.7 g。

窗口管理验证：`close_inactive_documents` 保留 `trial5_mechanism.SLDASM` 并一次关闭 15 个独立零件文档。运动和接缝脚本在每次干涉检查后都调用该接口，避免独立零件窗口累积。

证据：`cad/motion-native-checks.json`、`cad/seam-native-checks.json`、`cad/stl-origin-checks.json`、`cad/mechanism-verification.json`、`cad/trial5_assembled.png`、`cad/trial5_exploded.png`。

仍未验证：打印收缩与摩擦、真实质量与按键力、弹簧批次/疲劳/屈曲、触点安装与速度、完整 25 键拼接、PCB 铜层和实际元件。
