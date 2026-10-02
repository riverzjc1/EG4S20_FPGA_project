# Piano25 v3 数字样机包（2026-09-29）

> 用户已要求重新设计。优先入口：仓库 `docs/25键钢琴_重新设计交接_2026-09-29.md`。本目录保留为历史参考，原delivery ZIP保持不变；不是下一版冻结方案。

已生成原生CAD、原理图/PCB本地工程、Gerber、打印STL和独立扫描RTL。**不是生产放行，不是实物验收；约100元目标尚未有有效采购/代打报价支持。**

25键（15白/10黑），普通凯华BOX红轴直焊，不测力度。5块相同66×70×1.6 mm板；名义整机330×78×50.6 mm。短键、独立五键支架、打印枢轴/压条，底板使用3 mm板材，无新增MCU。

核心说明：仓库 `docs/25键钢琴_v3完整设计与首件验收_2026-09-29.md`；扫描接口：`docs/25键钢琴_v3接口与扫描规格_2026-09-29.md`。打包副本位于包内 `docs/`。

- `cad-final/piano25_rest.FCStd` / `.step`：200组件名义装配；19类零件原生实体。
- `cad-final/print_packet/`：60件打印零件清单、摆放STL；另有安装层适配试片。
- `cad-final/previews/`：真实网格渲染、爆炸图、A3 1:1底板钻孔模板。
- `pcb/Piano25_v3_native_BAT43_47k_20260929.epro2`：本地工程，仅Board2为当前候选。
- `pcb/Piano25_v3_BAT43_47k_20260929.zip`：当前CAM，不使用旧BAT42/10k文件。
- `src/hdl/`、`src/sim/`、`src/constraints/`：独立扩展，不修改主音游。
- `tests/digital_acceptance_audit.json`、`tests/scan_sim.log`：一致性与ModelSim验证。
- `cost_estimate.json`：条件性计划价，非成交报价。

已验证：19单件闭合实体/网格及STEP重开；完整FCStd/STEP重开；5姿态及9中间采样无名义实体穿透；PCB DRC0/0；ERC0错误/2警告（细项未核销）；CAM外形/孔位；扫描仿真85检查。epro2内容与在线几何一致，新工程恢复导入未测试。

未证明：公差、打印轴强度/回位、黑键偏置扭矩、真实接插件与线弯曲、二极管手焊热过程、全温电平、实际报价/库存、TD综合/下载/板测、音频/MIDI/主游戏集成。先做一个五键模块，不直接加工全部。

复现：`check_candidate.py` 检查交付物；`scripts/run_scan_sim.ps1` 运行仿真。CAD先把 `references/native_seed/` 与 `tools/finalize_freecad.py` 复制到纯英文目录，设置 `PIANO25_SEED_DIR` / `PIANO25_OUTPUT_DIR` 后用FreeCAD1.1 freecadcmd运行；输出选新目录避免覆盖基线。再运行 `reopen_and_motion.py`。必须看PASS标记和报告，不能仅看返回码。CAD为可编辑BRep，不是SolidWorks特征树/已求解运动配合。旧版本及停机前快照保留，SolidWorks保持关闭。
