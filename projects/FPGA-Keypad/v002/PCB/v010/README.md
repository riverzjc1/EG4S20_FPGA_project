# FPGA-Keypad v010：配套 v009 全包外壳的 PCB

已通过后台 EasyEDA API 修改并保存现有工程副本，完成于 2026-09-22。

- 工程 UUID：`58cc6ec8b7c541e48eddfe8b044e3d57`
- 修改位置：`Board1_1 → PCB1_1`，PCB UUID `13686a392ac4e440`
- 原始 PCB `3082758358800aab` 未执行修改操作。
- 未调用打开/激活文档、缩放、鼠标、键盘或电脑控制；DRC 使用 `userInterface=false`。

## 已完成

| 项目 | 结果 |
|---|---|
| 板框 | 唯一闭合矩形，94 × 28 mm |
| 安装孔 | 4 × Ø2.8 mm NPTH，无网络、非金属化 |
| 四孔中心 | 以板中心为原点，(−43,−10)、(−43,+10)、(+43,−10)、(+43,+10) mm |
| 孔距 | 86 × 20 mm，与 v009 外壳一致 |
| 键距 | 19.05 mm，已从导出的轴体定位孔核对 |
| 电路 | 19 个元件、36 个电气焊盘、134 段铜线、4 个过孔保持不变 |
| 保存 | `PCB_Document.save` 返回 true，保存后再次读回板框及孔位 |
| 原生 DRC | 修改前详细列表为空；修改后详细列表为空，布尔检查 true，保存后再次检查 true |
| 独立连通分析 | 10 个网络各自全部焊盘连接为一个组；含 LOCAL_KEY1–4 内部网络 |
| 制造文件 | 已导出 Gerber ZIP，CRC、毫米单位、板框和 NPTH 坐标复核通过 |

板框扩大后，四个安装孔移到外侧。机械孔到已分析铜线/焊盘/过孔的最小距离约 3.968 mm。几何连通分析采用铜线、过孔和焊盘包络，不替代原生 DRC；两项均已检查。

## 文件

- `pcb/FPGA_Keypad_v010_Gerber.zip`：制造 Gerber 和钻孔文件，可提交板厂预览。制板板厚选择 **1.6 mm**，板形尺寸小于 100 × 100 mm。未代下单。
- `pcb/PCB_v010_preview.png`：按实际 API 读回数据绘制的板框/孔位/铜线图，非 EDA 截图。
- `pcb/verification.json`：制造文件、孔位及连通分析记录。
- `pcb/before.json`、`pcb/after.json`：本次操作前后快照。
- `pcb/mutation_record.json`：修改记录、文档身份、保存读回和不变项核对。

原生编辑结果已保存在上述 EasyEDA 工程副本。本交付不包含另存的 `.epro2` 工程文件；JSON 快照不是原生工程替代品。

## 与外壳的关系

匹配 `../v009/FPGA_Keypad_FullCover_v009.zip` 中的三件外壳，外壳无需因本次 PCB 板框和孔位调整再改。v009 文档中“PCB 原生修改/DRC/Gerber 未完成”的历史状态由本次 v010 记录更新。

该 PCB 与外壳的孔位、板框、键距已完成数字核对，实物装配仍未试验。DSA 键帽的按压余量仍沿用 v009 中说明的标准兼容键帽假设。原 FPGA J1 pin 1 的实物方向未确认，本次未增加方向标记。R5–R8 使用已有约定：可选 100Ω，默认同孔跳线；不能直接空焊，否则对应按键断路。电源仍为 3V3。

Gerber 沿用了现有显示原点的导出偏移，板框坐标约 X=−2..92、Y=−3..25 mm；实际尺寸仍为 94 × 28 mm，四孔相对板中心坐标与上表一致。本轮未移动画布显示原点。

API 签名按厂家文档核对：[机械孔修改](https://prodocs.lceda.cn/cn/api/reference/pro-api.pcb_primitivepad.modify.html)、[板框线创建](https://prodocs.easyeda.com/en/api/reference/pro-api.pcb_primitiveline.create.html)、[无界面 DRC](https://prodocs.easyeda.com/en/api/reference/pro-api.pcb_drc.check.html)。
