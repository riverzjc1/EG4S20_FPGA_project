# Piano25 v001：25 键与 PCB 布局研究

2026-09-28。自制 15 白 + 10 黑键，五块相同 60×80 mm 无源扫描板。对应 X4；不拆用户的 XY-339，不使用外部处理器。

**当前仅为布局研究，不是可直接生产的机械/PCB 定稿。** 七种原生 SolidWorks 零件、35 个组件的静态装配、STEP/STL、Blender 展示与 PCB 外形 DXF 已生成。尚缺弹簧座、导向、轴承支撑、止挡、触点支架和实际元件；没有原理图/铜层/布线/Gerber。STL 用于几何交流，暂不建议整套打印。PCB 占位文件不可交给板厂当生产资料。

详细接线、模块音高分配和四轮打样安排见仓库 `docs/钢琴键盘扩展_PCB与打样安排.md`；机械与 FPGA 边界见 `docs/钢琴键盘扩展_概念方案.md`。

## 模型参数

- 白键节距 22 mm，宽 21.5 mm，长 185 mm，厚 8 mm；触面到 Y=82 mm，后段按黑键位置收窄。
- 黑键触面宽 11.5 mm，Y=85～145 mm；杠杆宽 7.5 mm、Y=85～185 mm；触面高于白键 12 mm。
- 轴线 Y=160 mm、全局 Z=39 mm；轴孔 3.3 mm 为 3 mm 轴的候选打印余量，须试片校准。
- PCB 外形 60×80×1.6 mm，四孔直径 3.2 mm；孔中心 `(4,4)、(56,4)、(4,76)、(56,76)` mm。
- 五块板 X=3+66r、Y=82、Z=8 mm。键床目前只有底板占位，没有支撑结构或外壳。
- 占位装配包围盒 330×204×55 mm；不含外壳、线缆、支架和元件高度。

## 工具来源与本机连接

采用 [hjbaard/SolidWorks-MCP](https://github.com/hjbaard/SolidWorks-MCP)，上游提交 `0148718d8008a5a356bb1674746e84608a151986`，包版本 0.5.0。本机 SolidWorks 2026 SP1.1，API revision `34.1.1`；MCP stdio 握手成功，列出 54 个工具，实际调用生成/保存原生零件、装配、导出和干涉检查。

上游只从 Windows ROT 获取运行实例，本机 ROT 无法找到实例，因此在本地副本 `binding.connect()` 加了显式 COM 激活后备。修改保存在 `tools/solidworks-mcp-local.patch`；该改动只影响 CAD 工具目录，不改变 FPGA 工程。源码位于 `E:/FPGA_CAD/tools/SolidWorks-MCP-hjbaard`，隔离 Python 环境在其 `.venv`。没有修改 Codex 全局 MCP 设置；本次由 Python MCP 客户端连接 stdio 服务。

生成工作目录为纯英文 `E:/FPGA_CAD/Piano25_v001`，归档位于本目录 `cad/`。装配引用生成时的零件路径；归档中也有全部零件，但跨机器重新定位引用尚未验收。STEP 是无需这些原生引用的几何交流版本。Blender 在独立后台进程中导入实际 STL 渲染，没有清空用户现有 Blender 场景。

本机重建命令（会覆盖指定输出目录内同名生成件，先保存人工修改）：

```powershell
& 'E:/FPGA_CAD/tools/SolidWorks-MCP-hjbaard/.venv/Scripts/python.exe' tools/build_solidworks.py --server 'E:/FPGA_CAD/tools/SolidWorks-MCP-hjbaard/.venv/Scripts/solidworks-mcp.exe' --out 'E:/FPGA_CAD/Piano25_v001'
python tools/pcb_outline.py --out 'E:/FPGA_CAD/Piano25_v001'
python tools/verify_layout.py --cad 'E:/FPGA_CAD/Piano25_v001'
& 'E:/program files/blender foundation/blender 5.2/blender.exe' --background --factory-startup --python tools/render_blender.py -- 'E:/FPGA_CAD/Piano25_v001'
```

## 验证范围与下一步

`cad/mcp-build-log.json` 记录实际 MCP 调用；`cad/layout-verification.json` 核对 35 个组件、静态零干涉、七种封闭 STL 的尺寸和五板×五键映射。静态零干涉不代表运动、触感、寿命或电气已验收，固定装配不能直接做机构运动仿真。

下一步是一个白键和一个黑键的可调机械试片，选定无源触点与弹簧、测量 A→B 时间，再完成通用扫描板原理图及 PCB。第一轮五板若通过即可覆盖全键盘；无需为免费次数设计四种不同板，也无需为了该布局重跑现有 S4 整机长测。
