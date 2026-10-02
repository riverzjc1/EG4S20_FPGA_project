# SolidWorks 启动故障与建模接口复核

2026-09-28，用户授权继续诊断。没有重装、修复Windows/.NET、清理临时文件、重置整个用户配置或上传报告；未提交Git。

## 实际结果

1. Rx 2026 窗口恢复可用，诊断显示操作系统、TEMP写入权限、磁盘空间与内存检查通过；提示无窗口SolidWorks残留进程，以及待重启操作。
2. 只读检查的Windows Update和Component Based Servicing重启标志均不存在，最近HotFix不是当日安装；不能据Rx的待重启提示断言.NET更新导致本次故障。SolidWorks进程中实际可见系统Framework64的 `clr.dll`、`mscoreei.dll`、`clrjit.dll`，与“完全没装.NET”不符。
3. 结束本轮无可见窗口的残留PID 26564（没有未保存的正式模型），通过Rx选择“对默认设置绕过SOLIDWORKS设置”，只对下一次会话生效。未选软件OpenGL，未执行任何清理选项。新会话PID 22152正常进入主页、没有.NET警告；UI新建零件成功。
4. 同一默认设置会话里，原MCP圆柱测试仍失败：`CreateCircleByRadius returned nothing`，但没有.NET弹窗，程序仍可操作。矩形10×10×1 mm测试随后通过，体积100 mm³、重建通过。因此圆形API失败不能再直接归因于.NET警告。
5. `add_disc`改为在创建圆时临时设置 `ISketchManager.AddToDB=True`，并在finally恢复原值。源代码与实际隔离环境安装副本同步。直径3 mm、厚12 mm的圆柱测试通过，体积84.8230016469 mm³，包围盒最小[-1.5,-1.5,0]、最大[1.5,1.5,12]；完全定义、重建通过。尺寸没有扩大以逃避故障。
6. 测试脚本结束后，computer-use重新观察到同一个SolidWorks主窗口和 `ProbeM3x12Shank`实体，软件未随脚本结束而退出。连接状态为 `user_control=true`。保留这个可用会话与Rx窗口，尚未完成v003全25键构建。

## 结论与边界

**已恢复一个可建模的默认设置会话，并修复了独立的小圆创建接口问题。** 原配置下的.NET启动警告具体原因尚未锁定。由于残留进程清理与默认设置启动是组合操作，不能单凭本次结果断言某个配置项或插件损坏；也不能标为.NET已永久修好。下次按原配置冷启动是否复现，仍待单独核查。

所有正式v002模型与v003已成功生成的五个新部件保持原样。默认设置对照不是模型重建，也不等于全25键机械验收。临时小测试不是打印文件。

## 全键动作接口的独立超时

继续构建已保存247组件的全25键总装，首次静止检查为0。原批量变换方法逐键调用单件方法，每次都枚举247个组件并取包围盒，25键姿态触发120秒COM等待超时。提示“可能有模态窗口”是通用超时文案，不是新的.NET崩溃证据：进程仍响应，窗口标题仍是总装；UI窗口枚举只有总装和Rx，抓图发现总装被最小化，未继续盲点。原构建脚本的finally复位也超时，因此不计运动通过。

批量方法已改为一次枚举精确实例名，不重复取无须的包围盒；每件仍调用原来的变换写入/矩阵读回核对，未扩大容差。源代码与隔离环境同步。停止失败脚本后用 `tools/check_full25_motion.py` 接续，分10件批次，先恢复琴键、弹簧包络与上垫片位置并保存，再独立确认静止为0。前几个批次实测约3.6～6.6秒，首次全半程和全按下均无意外干涉。完整运动通过与否必须看后续30项JSON，不能只看本段阶段结果。

## 依据与复现

- 用户界面检查使用computer-use技能；Rx默认设置模式按[官方Rx帮助](https://help.solidworks.com/2026/english/SolidWorks/sldworks/Chunk1455488726.htm)执行，仅下一会话生效。
- 小圆创建使用[官方CreateCircleByRadius说明](https://help.solidworks.com/2018/english/api/sldworksapi/SOLIDWORKS.Interop.sldworks~SOLIDWORKS.Interop.sldworks.ISketchManager~CreateCircleByRadius.html)的AddToDB路径，避开交互推断/捕捉，并恢复原工作模式。
- 连接保留用户控制按[官方UserControl说明](https://help.solidworks.com/2019/english/api/sldworksapi/solidworks.interop.sldworks~solidworks.interop.sldworks.isldworks~usercontrol.html)执行。
- 复核脚本：`tools/probe_solidworks.py`，模式 `status`、`box`、`disc`。实际stdio服务是 `E:/FPGA_CAD/tools/SolidWorks-MCP-hjbaard/.venv/Scripts/solidworks-mcp.exe`，不是全局MCP配置。
