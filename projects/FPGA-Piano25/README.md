# 25 键模块钢琴

作品使用的五模块级联钢琴外设，按 M0→M4 装配。

| 路径 | 用途 |
| --- | --- |
| `pcb/Piano_Schematic_R2.epro2` | 嘉立创 EDA 专业版原理图 |
| `pcb/Piano_PCB_v006_1.epro2` | 可编辑 PCB |
| `pcb/Piano_Gerber_v007.zip` | PCB 生产 Gerber |
| `mechanical/Piano_v10_ThreePlates.3mf` | 三盘打印文件 |
| `mechanical/native/` | 五个 v10 底座及 v09 运动装配 FreeCAD 源文件 |
| `mechanical/step/` | 对应 STEP 与整机装配 |
| `mechanical/keys/` | 黑白键的 STEP 与 SolidWorks 源文件 |

![PCB](pcb/PCB_preview.png)

v10 底座与 v09 琴键/运动装配是提交时的配套组合，保留其原版本名。XH6 接口定义与主板 J1 接线见 [硬件说明](../../docs/hardware.md)，元件按原理图选择。打印前先检查单位、孔位和自己的切片参数。
