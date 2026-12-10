# 复现指南

这套文件来自 2026-11-10 最终提交包，保留当时使用的 RTL、ROM、约束、工具和运行数据。下面分为直接运行、重新综合、仿真和 PC 编谱四个入口。

## 1. 下载与环境

建议在 Windows 10/11 的纯英文、无空格路径工作，例如：

```powershell
git clone --depth 1 https://github.com/riverzjc1/EG4S20_FPGA_project.git E:/FPGA_Repro
cd E:/FPGA_Repro
```

`--depth 1` 可以避免下载仓库过去较大的历史产物。

| 用途 | 环境 |
| --- | --- |
| 板卡运行 | HX4S20C / EG4S20BG256、HDMI 显示器、板卡下载器、USB TF 读卡器、专用 TF 卡 |
| 编谱与镜像制作 | Python 3.12；写卡使用 Windows PowerShell 5.1 |
| FPGA 构建 | Anlogic TD 6.2.1 Engineer，构建号 6.2.168.116 |
| RTL 仿真 | ModelSim 10.4，以及上述 TD 的 `sim_release/eg4` 模型 |
| PCB / 结构编辑 | 嘉立创 EDA 专业版、FreeCAD；其他 CAD 可打开 STEP |

TD 应从安路获取；本仓库也保留了此前的 [工具 Release](https://github.com/riverzjc1/EG4S20_FPGA_project/releases/tag/team-tools-20261005) 入口。安装与授权按厂商要求处理。

在 [repro-20261210](https://github.com/riverzjc1/EG4S20_FPGA_project/releases/tag/repro-20261210) 下载 `runtime-assets.zip` 和 `SHA256SUMS.txt`。先用 `Get-FileHash .\runtime-assets.zip -Algorithm SHA256` 对照校验，再**解压到仓库根目录**，与现有 `projects/` 合并。不要额外套一层目录。解压后应有：

```text
projects/rhythm_game_m2_virtual/
  firmware/TEST_ONLY_STATIC_GALLERY_20261103.bit
  tf_card/regions/*.bin
  media/piano/                 # 钢琴谱页、MIDI、示例曲包
  media/salamander/            # 原始钢琴采样及许可
  python-wheels/              # Windows x64 / Python 3.12 离线依赖
```

只看源码、编谱或做多数仿真时不用下载这些大型数据。必须运行实板时才需要固件和 TF 载荷。

## 2. 直接运行提交版本

固件 SHA256：

```text
d5ea546b7323fd6ef6e9c82c9d848d54efdc4a162c37496dcf004c7787421be8
```

先离线检查 12 个 TF 区域并生成镜像：

```powershell
python projects/rhythm_game_m2_virtual/tf_card/build_tf_image.py --verify-only
python projects/rhythm_game_m2_virtual/tf_card/build_tf_image.py
powershell -NoProfile -ExecutionPolicy Bypass -File projects/rhythm_game_m2_virtual/tf_card/Write-TF.ps1
```

镜像为 `tf_card/TF_playback.img`，大小 **848,297,984 字节**。脚本同时生成 `.sha256`。最后一条命令默认只检查镜像和写卡代码，不操作卡。

**实际写卡会覆盖所选 TF 卡前 848,297,984 字节，包括分区信息。使用专用卡，按实际盘符修改 `G`，备份目录要放在电脑上且尚不存在。** 在管理员 Windows PowerShell 中手动执行：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File projects/rhythm_game_m2_virtual/tf_card/Write-TF.ps1 -Drive G -BackupDirectory E:/TF_backup_before_repro -Write
```

脚本先备份受影响区域，再写入并逐字节回读校验。TF 使用固定扇区布局，不能通过把 `.bin` 文件拖进资源管理器来安装，也不要在写入后接受 Windows 的格式化提示。

断电插卡，连接 HDMI 和下载器。使用 TD Programmer 将配套 `.bit` 下载到 FPGA（先用 SRAM 方式验证）；Flash 固化按板卡手册操作。该文件名中的 `TEST_ONLY` 是提交时沿用的命名，保留原名便于校验，不表示另有一份需要寻找的正式固件。

当前 TF 数据包含曲目 1、2、3、4、5、20。音频经 HDMI 输出，显示器没有扬声器时，从显示器耳机口接音箱。操作和可选外设接线见 [硬件说明](hardware.md)。

## 3. 从源码生成固件

工程入口为 `projects/rhythm_game_m2_virtual/project/td_project/board_smoke.prj`，顶层 `m2v_board_smoke_top`。同目录 `.adc` / `.sdc` 是引脚和时钟约束，ROM 输入已经随源码保留。

在 TD GUI 中可以直接打开工程。要沿用提交时的具体选项，建议在该目录依次运行原有 Tcl：

```powershell
cd E:/FPGA_Repro/projects/rhythm_game_m2_virtual/project/td_project
$td = 'E:/Anlogic/TD_6.2.1_Engineer_6.2.168.116/bin/td_commands_prompt.exe'
& $td run-synthesis.tcl
& $td run-physical.tcl
& $td repair-clock.tcl
& $td bitgen.tcl
```

把 `$td` 改成自己的安装位置。每步成功后再执行下一步。`repair-clock.tcl` 保留提交时使用的 HDMI 路径 ECO；若修改了设计、层级或工具版本，应重新检查其适用性。

生成文件位于当前 `td_project`，包括 `s4_pr.db`、`s4_phy.area`、`s4_phy.ts`、`s4_pr.timing` 和 `.bit`。检查 setup/hold、TNS、资源和 DRC 后再下载。`run-physical.tcl` 输出结束标记不等于时序达标。

[`tests/`](../projects/rhythm_game_m2_virtual/tests/) 内保留的是最终提交时的原始报告：18,613 LUT、10,273 FF、60 BRAM9K、13 BRAM32K、9 DSP，setup +0.265 ns、hold +0.024 ns、TNS 0。报告不是本次整理重新综合得到的结果，也不保证不同环境生成逐字节相同的 bitstream。

## 4. 运行 RTL 仿真

沿用提交包的 `check.do` 源码顺序；下面的入口会把输入复制到新的英文目录，并替换其中厂商库的旧绝对路径。

```powershell
$p = 'E:/FPGA_Repro/projects/rhythm_game_m2_virtual'
& "$p/validation/scripts/run_background_zoom_validation.ps1" `
  -BuildRoot "$p/project" `
  -RunRoot E:/FPGA_Sim/repro_check_01 `
  -TdRoot E:/Anlogic/TD_6.2.1_Engineer_6.2.168.116 `
  -ModelSim E:/modeltech64_10.4/win64/vsim.exe `
  -Cases bmp_quality,board_pause,settings_display
```

路径按安装位置替换；`RunRoot` 必须不存在且不含空格或中文。SDRAM 模型默认使用仓库随附文件，也可通过 `-SdramModel` 指定。默认不传 `-Cases` 会运行原有 7 项画面/控制检查；其余钢琴检查见脚本的 `ValidateSet`，共 13 项。

成功时各项输出 `PASS:`，运行目录保留 `summary.json`、输入哈希和日志。部分测试加速了扇区输入，仿真通过仍需结合实际 TF、显示器和板卡验证。

## 5. PC 工具与素材

```powershell
python -m pip install -r projects/rhythm_game_m2_virtual/tools/m6_chart/requirements.txt
cd projects/rhythm_game_m2_virtual/tools/m6_chart
python -m unittest discover
python chart_cli.py inspect examples/CUSTOM-A.csv --song 0
```

完整命令见 [PC 工具说明](../projects/rhythm_game_m2_virtual/tools/m6_chart/README.md)。也可使用 Release 内的 wheels 离线安装。谱面、单曲包、钢琴和菜单数据工具均保留；最终 ROM 已生成，普通构建不用先重做美术或钢琴采样。采样再生成另需 NumPy、SciPy、FFmpeg，脚本参数见 `--help`。

## 已知限制

- 这是一套比赛工程，工具链与外设接线针对 HX4S20C，移植到其他板卡需要自行调整。
- `tf_raw.ps1` 的单曲更新入口还保留作品专用卡身份检查；新卡先用整镜像流程，离线编谱可直接使用。不要为了绕过检查随意写其他磁盘。
- 部分媒体生成工具依赖 Windows 字体；画面再生成可能受字体版本影响。
- 厂商加密 IP 需要兼容 TD/仿真环境。整理时未在全新电脑上重新完成综合、烧录与整机长测。
