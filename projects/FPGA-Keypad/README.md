# 四键盒

用于主板外接四键输入的最终提交制造文件。

| 路径 | 用途 |
| --- | --- |
| `pcb/Keypad_Project.epro` | 嘉立创 EDA 专业版可编辑工程 |
| `pcb/Keypad_Gerber_v011.zip` | PCB 生产 Gerber |
| `pcb/PCB_preview.png` | 板面预览 |
| `mechanical/FullCover_v009.FCStd` | FreeCAD 结构源文件 |
| `mechanical/Carrier_v009.3mf`、`Cover_v009.3mf`、`Tray_v009.3mf` | 打印文件 |
| `mechanical/assembly_v009.png`、`exploded_v009.png` | 装配与爆炸图 |

![PCB](pcb/PCB_preview.png)

![装配](mechanical/assembly_v009.png)

CN1.1～4 为四键信号，CN1.5 为 3.3 V，CN1.6 为 GND。主板接法见 [硬件说明](../../docs/hardware.md)。生产前在 EDA/CAD 中检查文件，元件按工程原理图选择。
