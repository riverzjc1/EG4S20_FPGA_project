# FPGA-Keypad v001 交付物

本目录是 FPGA-Keypad 键盘 **v001** 版本的可交付文件快照，供队友直接取用。

## 键盘盒/ —— 机械结构件

| 文件 | 说明 |
| --- | --- |
| `All_in_one.3mf` | 全部结构件合一的打印文件。含 5 个网格对象，19884 顶点 / 39836 三角面，外形 121.18 × 124.85 × 25.03 mm，单位 mm |
| `fastener_review_v001.blend` | 紧固件评审的 Blender 源文件 |

## PCB/ —— 电路工程

| 文件 | 说明 |
| --- | --- |
| `ProPrj_FPGA-Keypad-v001.epro2` | 嘉立创EDA专业版工程文件（原理图 + PCB） |

## 使用备注

- **打印**：`All_in_one.3mf` 用 Bambu Studio 打开即可（已实测可正常加载并渲染）。
- **3MF 校验**：`All_in_one.3mf` 可解析、几何预检通过；lib3mf 严格模式会报 `Unknown Model Metadata`，原因是 Bambu Studio 写入了厂商自定义元数据，**不是几何缺陷**。
- **PCB 工程**：`.epro2` 用嘉立创EDA专业版打开。

## 版本

- 版本：**v001**
- 后续修订请新建 `v002/`、`v003/`，不要覆盖本目录（便于追溯与对比）。
