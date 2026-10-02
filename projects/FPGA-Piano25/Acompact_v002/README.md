# Piano25 A紧凑版 v002

**机械样机模型与数字验证已完成；实物、PCB布线和报价未验收，不是整机下单包。**

![实际CAD渲染](previews/assembled.png)

- 外形303×96×41.8 mm（含脚垫，不含柔性线尾）；25键、19 mm白键节距。
- 金属共轴、琴键防脱及侧向限位、弹簧轴回位、25个可调下止挡、底板与PCB紧固、沉头后盖。
- 3块94.5×65 mm PCB机械接口。31件打印件收敛为11种；本地参考切片275.23 g。
- 276个闭合实体/STL；静态穿透为0；1432项键对固定件包络筛选后的采样求交及360组邻键状态通过；25个上下止挡及防脱、横向约束负例通过。

## 打开文件

|用途|文件|
|---|---|
|FreeCAD原生总装|[Piano25_A_mechanism_v002.FCStd](cad/Piano25_A_mechanism_v002.FCStd)|
|通用CAD总装|[Piano25_A_mechanism_v002.step](cad/Piano25_A_mechanism_v002.step)|
|打印件数量、方向与分组|[print_manifest.json](cad/print_packet/print_manifest.json)|
|检查结果汇总|[verification_summary.json](tests/verification_summary.json)|
|内部结构|[inside.png](previews/inside.png)|
|白黑键局部剖看；仅渲染裁切|[one_key.png](previews/one_key.png)|
|装配、BOM、预算与验收边界|[核心说明](../../../docs/25键钢琴_A紧凑版_v002_机构与装配说明_2026-09-29.md)|

原生文件是带组件标签的BRep零件集合，几何由参数化Python脚本生成；不是带求解器约束的Assembly工作台装配。旋转、止挡与碰撞由保存文件上的独立脚本检查，不把零件摆放等同已求解运动学。

`cad/*.stl`使用总装坐标，仅用于渲染/审计；**打印请用`cad/print_packet/`的已定向零件及数量清单**，不要整体打印。黑键后臂需要支撑，正式孔径/桥接效果须先试片。底板DXF与PCB机械DXF在`manufacturing_reference/`，都是参考图；后者没有铜层，不是Gerber。

## 复现

FreeCAD在纯英文工作目录`E:/FPGA_CAD/Piano25_Acompact_v002`运行，脚本归档于`tools/`。生成器为`build_mechanism.py`；独立重开验收为`audit_mechanism.py`与`audit_retention.py`；STL边审计为`check_meshes.py`；打印姿态导出为`prepare_print.py`。调用FreeCADCmd时必须查看显式PASS，不能只看程序退出码。

参考切片使用本机Bambu Studio A1 0.4配置、0.20 mm层高、4壁、20%填充；参数与摘要在`tests/slice_*.json`。275.23 g是本地切片值，包含单件支撑/裙边，未计批量排版变化；未打印或取得供应商报价。不发布适用于未知机器的生产G-code。

## 待实物/电气核销

逐键止挡需按实际开关压缩量3.1±0.15 mm校准，验证偏按回位、轴孔/键尾间隙、载荷与防松。PCB封装钻孔、原理图、布线、ERC/DRC、排线焊盘、主机针号和新RTL仍需完成。约100元是含运费的目标上限；打印需全套报价控制在约25元，尚未落实。

保留v001、外观概念图和v3历史文件。未采购、提交Git或推送，未修改四键音游主工程。
