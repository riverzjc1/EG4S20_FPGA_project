# Acompact v003 保留候选

2026-09-30 用户要求重新比较开关，优先长杠杆微动，并降低手焊难度。**本目录是键盘轴＋SOIC贴片候选，不是微动版本，不应直接下单。** 当前工作方向见 [v004长柄微动与手焊改版](../../../docs/25键钢琴_v004_长柄微动与手焊改版_2026-09-30.md)。

本候选只有一个94.5×65 mm PCB设计，按5块相同裸板、装3块、2块备用组织。嘉立创项目 `FPGA-Piano25-Acompact-v003`，项目/原理图/PCB标识见 `pcb/native_project.json`。最新原生PCB DRC0；原理图复核0浮空、无线段脱网、ERC0错误0警告（修正BOM字段后）。仅为这个候选的结论，新器件/新封装必须重验。

`pcb/Piano25_Acompact_v003_common_DRC0.zip` 是此前导出的候选Gerber；`pcb/cam_audit.json`独立核对板框、9闭窗/1侧缺口、14非镀孔、20开关触点孔、12接插件孔、90过孔。CAM图只渲染已支持的铜/丝印语法，未完成阻焊/钢网放行。旧离线route_plan并非最终原生布线的逐段副本，应以原生工程和实际Gerber为准。

原理图及PCB已在嘉立创保存；原生状态快照不是可独立恢复的epro2。原理图PDF导出接口未返回有效文件，未声称成功。BOM已校正具体料号；`electrical/bom_verified_v003.json`区分全装一板和实际三板数量，仍不用于采购新微动版本。

机械v003生成工作路径 `E:/FPGA_CAD/Piano25_Acompact_v003`，源准备脚本见 `tools/prepare_mechanical_v003.py`。已针对实际焊脚/插座和线束包络修改支撑，上一轮名义静态与离散运动检查无干涉；后续调整了主机线束实体以处理STEP导出差异，最新完整STEP重开验收尚未完成。没有把它作为通过的整机制造文件。包络不验证真实线材弯曲半径或100 mm线束的余线安置。

主机电气接口不随开关改变：3.3V，H13时钟、H14装载、J14数据；约束片段见 `src/constraints/piano25_serial_gpio_fragment.adc`，主机线表见 `electrical/host_harness.csv`。未合并扫描RTL、未TD实现/下载、未实物装配/板测、未报价/采购/下单、未提交Git。

