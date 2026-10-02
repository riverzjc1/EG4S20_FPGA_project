# PCB v001 接续证据

2026-09-29。此目录记录原生设计读回、检查与制造草稿核查；不是实物或制造放行。

## 后续联合装配审查：未通过直接装配

`assembly_audit_20260929/fit-audit.json`、三张PNG及`piano_pcb_REVIEW_ONLY.blend`为v003验证STL与真实PCB坐标的独立合并审查，元件为包络，不是厂家STEP。四孔名义匹配，但板侧与底架边界止挡0mm余量；首架Exact网格交集名义0、X±0.2mm敏感性测试各约1.92mm³。50个触点/安装座、插头线缆与FPGA转接线未完成，结论`DIRECT_ASSEMBLY_NOT_ACCEPTED`。未改正式CAD/PCB，源文件哈希不变。见核心`docs/25键钢琴_PCB与总装联合验收_2026-09-29.md`；本轮SolidWorks.NET告警仍在，不计新的原生验收。

## 最新：用户要求的规整布线已落地

当前 **STRUCTURED_ROUTING_NATIVE_DRC_PASS_NOT_FOR_FABRICATION**。铜线段 1551→233、过孔 113→37；下层横向总线、上层五组重复通道；原生 DRC 和原理图 ERC 都为 0 错误/0 警告。未改板框、开槽、孔、接口针序或主工程 RTL。下方“86 项未连接/未导出”等是历史，不覆盖本节。

- `2026-09-29-before-structured-routing.json`：重构前坐标快照，旧 Gerber 在 `../draft_exports/Piano25_pre_cleanup_DRC0_Gerber.zip`，可据快照重建旧铜线。
- `2026-09-29-structured-routing-native-final.json`：233 段铜线、37 过孔、109 焊盘、4 个锁定孔禁布区、27 组件，以及 DRC/ERC。
- `2026-09-29-structured-routing-r2-final.json`：最后 J/D 位号避让、原生属性读回与最终 DRC/导出。
- `2026-09-29-structured-routing-write-log.json`：写入、过孔处显式分割和丝印修改；最终 r2 JSON 另记录后续位号修改。
- `2026-09-29-structured-gerber-r2-audit.json`：真实导出文件 SHA、60×50 带槽板框逐点检查、92 个 PTH（含 37 过孔）及 4 个 3.2 mm NPTH 检查。
- 同名 `_both.png` / `_top.png` / `_bottom.png` 直接从真实 Gerber/钻孔渲染，已视觉查看；不是规划图。底层按顶视坐标表示。
- `2026-09-29-structured-routing-plan.json` / `_layer*.png` 是原生写入前离线候选；不替代原生 DRC 或实际制造导出。
- 最新 ZIP 在 `../draft_exports/Piano25_structured_r2_DRAFT_NOT_FOR_FABRICATION_20260929.zip`。Via 钻孔文件是 PTH 子集，不重复叠加。无钢网或 SMT 放行。
- `../draft_exports/assembly_bom_candidate.json` 原生排除 SJ、仅一块板实装上拉；外部触点和线束另计，不是采购订单。

可导入原生本地工程备份、插头/线缆高度与运动空间、实际制造堆叠、器件最终封装/低电平/触点测试尚未完成。JSON 快照不宣称能导入原生工程。Computer Use 即使用户重新授权仍报告 Esc 中止，因此未继续该接口输入；设计专用接口与保存、导出正常。详见核心进展文档最新章节。

## 前序历史

当前工程 UUID：`1447f17a273241109956b25caca2e4a9`。
主板：`Piano25-Scan`；原理图页：`20b360229919f007`；PCB：`92c11782c347e03b`。

不要用 `Board1_1` / `Board1_2` 两个空重试板继续设计，不删除它们前先核状态。

最新实测为 `2026-09-29-compact-layout-partial-routing.json`：用户已确认总线导入，27 个 PCB 组件、109 个焊盘；紧凑布局和四个原生多层安装孔禁布圆已读回。十条键局部线路和五个焊桥外的行选择引线/过孔已实际写入；后者 DRC 为 86 项未连接、无新增短路或间距项。尚不是整板布线/制造通过。

`routing-input.json` / `routing-plan.json` / `tools/plan_routes.mjs` 用于离线候选规划，不是制造数据；规划输入的焊盘角度来自原生 getAll（弧度），过孔实际尺寸仍须核制造输出。Computer Use 报告 Esc 中止后未继续窗口输入。

完整原理图人工接口审查、焊桥独立焊盘映射/阻焊、总线封装与线缆、完整布线、DRC 与制造导出尚未验收。下方 25 件/同步未确认/未布线是历史阶段，不覆盖上述新状态。

最新状态为 `2026-09-29-row-bus-draft.json`：五对裸铜行选择焊盘已创建，原理图 SJ 符号原生标记排除 BOM/PCB（包装列表标记不可靠）；J6/J7 候选已在原理图并联接线，19/20 为 No Connect。32 个原理图器件、28 网，原生 ERC 0 错误/0 警告；PCB 总线同步未确认，仍 25 件，未布线。独立 SJ 焊盘必须人工核网表映射，不能称原生组件封装已完成。自建封装几何写入失败，library 草稿不用于制造。

`C5156671_datasheet_unreviewed.pdf` 保留下载时旧文件名，现已渲染为 `C5156671_dimensions_review.png` 并视觉阅读。裸座约 33×8.4 mm、标注高度 8.6 mm，插头与线缆高度未核验。用户整体截图已证实基础通道初摆可见，D 位号随后改为正向但需改后截图核查。

前序初摆数值状态见 `2026-09-29-initial-placement.json`：同步后读回 25 个元件；其中未视觉验收文字已由最新用户整体截图更新。用户孔径截图确认 J1 pin 2 原生钻孔 43.3 mil，API 4.3308 的倍率读数不能作为修改实际孔径的依据。`native-readback.json` 与 `post-sync-readback.json` 保留为前序阶段历史证据，其待确认文字不覆盖最新用户核查。
