# Piano25 A compact v001

用户已选择A炭黑外观并授权缩小/采用普通按键。此目录是独立的结构初设，不覆盖历史设计。

**LAYOUT_ONLY / NOT_FOR_MANUFACTURE**：301×90×30 mm，25键；3块同版94.5×72 mm PCB布局。普通轻触开关候选+导向键帽；6颗74HC165串行读取，无MCU、无压电传感器。

- 主文档：[结构与电气初设](../../../docs/25键钢琴_A紧凑版_结构与电气初设_2026-09-29.md)
- `cad/Piano25_Acompact_layout_v001.FCStd`：FreeCAD原生BRep布局（不是SolidWorks特征树/已求解配合）。
- `cad/Piano25_Acompact_layout_v001.step`：中性总布局。
- `cad/previews/assembled.png`、`top.png`、`inside.png`、`one_key.png`：实际CAD渲染。
- `cad/audit.json`：几何有效性、重开、尺寸、静态相交与相邻键采样检查。
- `cad/switch_placement.json`：同板槽位、装配差异及坐标。
- `cad/*.stl`：渲染网格，**不可直接投产**；没有打印清单。
- `electrical/architecture.json`：连接规格，非ERC通过原理图。
- `electrical/key_map.csv` / `mapping_audit.json`：串行位序和独立模型核对，不是RTL仿真。
- `references/TS-1102-5016.pdf`：实际读取的SOFNG厂家资料；采购候选的行程/过行程信息不足，不能制造放行。
- `sources.json`：采购页面、读取记录及预算性质。

模型未包含完整固定件、防脱、下止挡、线束及PCB走线。导向配合、活动头直径等未知项已显式标记。单个开关的供货已查到，不等于整个系统供货/报价落实。100元仍是目标，条件预算约100.48元，不能当成交价。

## 命令行重建

将`tools/build_layout.py`复制到纯英文目录，然后在PowerShell运行；输出使用新的英文目录以保留旧结果：

```powershell
$env:PIANO_A_OUT='E:/FPGA_CAD/Piano25_Acompact_v001/rebuild/cad'
& 'E:/Program Files/FreeCAD 1.1/bin/freecadcmd.exe' 'E:/FPGA_CAD/Piano25_Acompact_v001/build_layout.py'
python 'E:/AAA_deepseek_workspace/mission_2026_8_16/FPGA比赛/projects/FPGA-Piano25/Acompact_v001/tools/render_layout.py'
```

必须检查日志中的`PASS_A_COMPACT_LAYOUT_NATIVE_STEP_REOPEN`，不能只看FreeCAD退出码。Python渲染使用numpy、Pillow。

`check_mapping.py`读取本目录`cad/switch_placement.json`，在本目录生成电气设计连接表与核对结果。所有新文件均未commit/push，没有调用SolidWorks或UI控制。
