# Piano25 v002：放入轴槽、盖压条的试装机构

源模型由本机 SolidWorks 2026 + 已测试的 hjbaard/SolidWorks-MCP 生成，工具连接见 v001 README。输出工作目录 `E:/FPGA_CAD/Piano25_v002`；本目录 `cad/` 是归档。未提交 Git、未采购/打印/板测。

**2026-09-28 当前状态：CAD/计算基线通过，实物验收未开始。** 静止、9 个五键运动姿态、5 个模块接缝/硬件姿态和 22 件 STL 原点复核通过。原先每个运动姿态固定多出的 5 对干涉，是检查脚本把弹簧刚性包络和上端垫片搬到同一坐标造成，现已分散停放。白键约 0.0002 mm³、黑键约 0.0196 mm³ 的键/软止挡接触被保留为柔性压缩记录，非键/软垫或体积超过 0.05 mm³ 仍按意外干涉失败。详见 `tests/2026-09-28-cad-verification.md`。

SolidWorks MCP 增加了 `close_inactive_documents`：保留当前总装、关闭干涉检查导致的独立零件文档。实测一次关闭 15 个零件文档，九个运动检查后仍只保留一个 SolidWorks 进程；每次重检必须继续串行。

本版加入开放轴槽、连续支撑 V 槽、导向片、压条、后部螺母插槽、弹簧杯/导向柱、软/硬止挡与 PCB 固定柱。用户要求装配简单，因此每个键无需自己的螺丝或销钉；弹簧和端面垫片放入即可。

核心参数、BOM、采购规格与装配步骤见仓库 `docs/钢琴键盘扩展_装配与弹簧选型.md`。本版 PCB 占位为 60×50 mm；v001 的 60×80 mm 留作历史布局，不适用本版机构。

`trial5_mechanism.sldasm/.step` 是 C～E 五键试装机构；先只打印/装 C、C♯、D 三键也可。`frame_common` 为中间模块，`frame_first/frame_last` 有首尾挡墙；`frame_trial` 在两端都有挡墙，仅用于单块试装，不能重复作为整套五块底座。完整 25 键机构装配尚未验收。

`spring_envelope*` 是空心包络，不是弹性实体或制造绕线模型。Blender 的螺旋弹簧是展示示意；M3 螺纹也没有应力/牙型分析。原生装配与 STEP 必须保留该限制。

工具顺序（同名输出会覆盖；人工修改应另存）：

```powershell
& 'E:/FPGA_CAD/tools/SolidWorks-MCP-hjbaard/.venv/Scripts/python.exe' tools/build_mechanism.py --server 'E:/FPGA_CAD/tools/SolidWorks-MCP-hjbaard/.venv/Scripts/solidworks-mcp.exe'
& 'E:/FPGA_CAD/tools/SolidWorks-MCP-hjbaard/.venv/Scripts/python.exe' tools/build_seam_validation.py --server 'E:/FPGA_CAD/tools/SolidWorks-MCP-hjbaard/.venv/Scripts/solidworks-mcp.exe'
& 'E:/FPGA_CAD/tools/SolidWorks-MCP-hjbaard/.venv/Scripts/python.exe' tools/reexport_verify_origins.py --server 'E:/FPGA_CAD/tools/SolidWorks-MCP-hjbaard/.venv/Scripts/solidworks-mcp.exe'
python tools/verify_mechanism.py
python tools/write_assets.py
& 'E:/program files/blender foundation/blender 5.2/blender.exe' --background --factory-startup --python tools/render_mechanism.py -- 'E:/FPGA_CAD/Piano25_v002'
```

`--resume` 只用于源码/尺寸不变时继续失败运行；它复用已有同名零件，源码改动后不能用它冒充重新生成。原生装配引用本机生成目录；归档提供全部零件，但跨机器引用重定位未经验证，几何交流可用 STEP。

检查文件包括 `mechanism-mcp-log.json`、`motion-native-checks.json`、`mechanism-verification.json`。通过范围以检查报告为准；CAD 能核对空间、行程与计算，不能验证实际触感、打印寿命、弹簧疲劳或传感器。实际按键重量/动作力和弹簧刚度要实测后校准。

25 键当前模型的实体打印体积上限为 1187.2 cm³，按 1.27 g/cm³ PETG 为 1507.7 g；这是 100% 实心上限，不是切片报价重量。低成本打印与木底板减重路线见根目录 `docs/钢琴键盘扩展_装配与弹簧选型.md`。

PCB 包络与 DXF 的后边缘有两处 6.8×12.4 mm 开口，避开黑键硬止挡；不能以完整矩形代替。执行模型检查时及时关闭已保存的零件窗口，仅保留当前装配窗口。

本机 MCP 另修复 STL 默认平移到正坐标的问题：导出时暂时启用保持原点、导出后恢复设置；补丁见 `tools/solidworks-mcp-local.patch`。`reexport_verify_origins.py` 会逐件从原生零件重导出并比较 STL 与原生包围盒，结果为 `stl-origin-checks.json`。v001 渲染也已按原生原点重新对齐，原生 SolidWorks/STEP 始终不受 STL 平移影响。

模块连接处和 M3 光滑硬件包络用 `build_seam_validation.py` 单独检查，输出 `seam3_validation.sldasm/.step` 与 `seam-native-checks.json`。螺纹牙型/强度没有建模，PCB 轻载打印孔的实际拧紧效果须试片核定。
