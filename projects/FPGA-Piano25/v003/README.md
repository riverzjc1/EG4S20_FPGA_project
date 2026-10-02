# v003｜完整25键、木底板承力的轻量版

用户要求一次外包加工的完整机构，不再把三键试打作为继续建模的前置条件。v003 保留 v002 的琴键、轴槽、弹簧座、导向和压条几何，删去底架底部4 mm，再对剩余2 mm定位皮开窗；木板顶面与底架底面都在装配 Z=4。

## 当前证据

工作目录 `E:/FPGA_CAD/Piano25_v003`；构建脚本为本目录 `tools/build_full25.py`。

- 已有完整25键原生总装 `piano25_wood.sldasm` 和STEP，247个组件，首次静止干涉为0；原生零件/总装/STEP/STL共65件已备份到 `cad/`。
- 三种轻量底架、木板、钢轴和M3×12螺钉包络共6种新件的原生/STL原点核对通过。15种复用件STL与v002的SHA-256一致，未修改v002原件。
- 21种STL闭合且各为一个连通实体，21种原点核对；5种键各501次连续行程计算通过。实心PETG等效1081.9g，比v002少425.8g（28.2%）。
- 全25键30项运动姿态均无意外干涉；恢复静止后再次检查为0。核收为 `PASS_CAD_AND_CALCULATION_ONLY`，见 [验收记录](tests/2026-09-28-full25-verification.md)。
- Bambu Studio实际本地参考切片：35件合计723.27g，PLA琴键392.98g、PETG底架/压条330.29g；9种件无切片警告。包含单件支撑/裙边，不是商家拼盘或实物称重。

## 直接交给商家的文件

- [整套制造询价包](cad/Piano25_v003_制造询价包.zip)：9种建议摆放方向的STL、数量、物料、木板A3孔位SVG、切片重量参考。可以一次询整套报价，无需先打印三键；不是“首件零返工”保证。
- [商家说明](cad/print_packet/README_给代打商家.md)；[木板孔位](cad/print_packet/wood_drilling_A3_1to1.svg)（A3、100%打印，先量100mm校准线）。
- [完整STEP](cad/piano25_wood.step)；[原生总装](cad/piano25_wood.SLDASM)。本机原生工作目录仍是 `E:/FPGA_CAD/Piano25_v003`；复制到别的电脑如缺引用，在同目录查找21个SLDPRT，或打开无外部引用的STEP。总装不可整体打印。
- [装配图](cad/piano25_assembled.png)、[分解图](cad/piano25_exploded.png)。图中PCB只是包络，弹簧圈形只用于展示，不能作为弹簧加工图。

## 方式、预算与重量

推荐FDM/FFF：0.4mm喷嘴、0.2mm层高、4道外壁、5层顶底；琴键PLA/20%填充，底架与压条PETG/25%。室内轻载且预算更紧时可向商家另询全PLA版本，不用树脂或木粉耗材。黑键侧放需要床面支撑，支撑/毛刺应清除，关键槽孔不得擅自缩放。

按用户提供100元/kg口径，723.27g参考用料仅重量折算约72.3元，不含最低起印费、材料/颜色差价、运费、弹簧、木板、轴及五金；整套≤100元仍需实际报价。木板6mm体积445.2cm³，按密度0.5～0.8g/cm³假设约223～356g；加金属轴/五金、弹簧、空PCB和脚垫/线束估算余量，键床约1.1～1.3kg，不包括FPGA板、外壳、电源。实际材料与整机重量必须称重。

切片参考保存在 `cad/slice_reference/`，每种件的result.json、3mf、G-code与完整参数均保留；**参考G-code不能直接用于不同商家/机型**，制造交换用上面的STL包。命令方式按[Bambu官方CLI文档](https://github.com/bambulab/BambuStudio/wiki/Command-Line-Usage)加载完整机器/工艺/耗材配置。

## 复核入口

`tools/verify_full25.py --cad <cad目录>` 独立核对21网格/原点、15复用SHA、弹簧与间隙、30运动JSON及初末静止JSON，不会重新操作SolidWorks。`tools/check_full25_motion.py --server <实际stdio服务>` 可在当前可用SolidWorks会话重跑动作检查，不重建零件；必须串行并保留用户其它项目。`tools/write_manufacturing.py` 重新生成询价包，`tools/slice_weight_reference.py` 重跑本地切片。

## 交付边界

只打印25琴键、5底架、5压条，共35件、9种STL。350×212×6mm木底板承力，不打印；D3×329.5mm钢轴、25只OD6/L20弹簧、毛毡、M3五金另购。木板螺钉M3×12、压条M3×16、PCB候选固定M3×6，不能照搬旧版M3×8。

目标是一次询整套外包制造，不把三键试打作为继续工作的前置。仍无实物装配、打印摩擦/寿命或木板平整度验证；PCB/双触点/FPGA输入电路未完成，不能说通电即用。

## 环境恢复与历史停点

**最新恢复状态：当前默认设置会话已完成全25键构建与检查。** 用户继续授权后，Rx正常可用，清除本轮残留进程并以默认设置启动后不再出现.NET警告；矩形测试通过。小圆失败在无警告会话仍复现，已独立修正MCP `add_disc` 的AddToDB调用；后续全键批量变换超时也已修正重复枚举开销，保持逐件矩阵读回校验。没有永久重置配置或重装软件，原配置的具体启动故障尚未锁定。完整过程见 [恢复复核](tests/2026-09-28-solidworks-recovery.md)。本节下方保留此前停点，不能覆盖本页最新结果。

后续用户授权实际操作，确认点“确定”后 SolidWorks 关闭。复试小圆柱仍返回草图失败。连接适配器已补加 `sw.UserControl=True`，状态实测为true，但没有消除 .NET 弹窗或关闭现象，不能将适配器修改算作环境恢复成功。

本地诊断压缩包 `C:/Users/sanduo/AppData/Local/SOLIDWORKS/CXPA/20260928225331_34.1.1.0011.zip` 仅包含5180字节的 `SolidWorksPerformance.log`，记录.NET版本但没有明确异常模块或堆栈。WER所见SolidWorks报告是7月3日旧报告。自带2026版Rx诊断工具启动后也未出现可操作窗口，未执行安全模式或清理。未上传诊断数据，未修复或重装系统组件。自动测试已停止；正式模型仍停在下述五个新零件。

创建 M3×12 螺钉占位件时，`add_disc` 报 `Circle sketch failed: CreateCircleByRadius returned nothing`；脚本退出。同时观察到 SolidWorks 的“没能装入 Microsoft .NET Framework”弹窗，二者的具体因果尚未确定。后续可见窗口消失，主进程仍存在；computer-use 输入/刷新失败后停止输入。

只读注册表检测到 `HKLM/SOFTWARE/Microsoft/NET Framework Setup/NDP/v4/Full` 的 `Release=533509, Install=1`，对应已安装 .NET Framework 4.8.1：[微软版本检测文档](https://learn.microsoft.com/en-us/dotnet/framework/install/how-to-determine-which-versions-are-installed)。它满足 [SolidWorks 2026 安装指南](https://files.solidworks.com/Supportfiles/SW_Installation_Guide/2026/English/install_guide.pdf)的版本要求；不说明运行时加载必然正常。未改系统设置、重装软件或杀进程。

先确认当前 SolidWorks 会话，再恢复构建。`--resume` 仅可跳过几何未变化且三种导出齐全的零件；当前脚本后面的总装/30个运动姿态尚未实际执行，源码中的检查计划不等于验收证据。
