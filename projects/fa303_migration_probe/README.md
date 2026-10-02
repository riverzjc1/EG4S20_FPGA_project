# FA303迁移验证

本目录记录EG4X20BG256替代候选的实际TD转换试验，不是完整FA303媒体工程。2026-09-30已完成原01闪灯仿真、TD实现和测试位流，以及现有游戏场景的生命周期回归与TD诊断实现。

结果与限制见 [资料审查和转换报告](../../docs/FA303替代板资料审查与TD转换_2026-09-30.md)。精简原始证据在 `tests/evidence/`，完整工程在 `E:/FPGA_Sim/fa303_probe_20260930_05/`。原资料包与HX4S20C工程未改动。

- `scripts/run_probe.py`：从原ZIP读取01例程、转换XML工程、运行ModelSim/TD及游戏探针，记录结果与输入哈希。
- `src/sim/tb_fa303_led.sv`：缩短参数的复位/翻转/重新开始测试，保留厂商RTL行为。
- `src/hdl/fa303_game_logic_probe.v`：只连线包装现有游戏场景，启用生命周期。没有板级引脚合同，没有SDRAM/HDMI，不能下载。

复现时从仓库根目录执行，运行目录必须不存在且全英文、无空格：

```powershell
& 'C:\Users\sanduo\.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe' .\projects\fa303_migration_probe\scripts\run_probe.py --run-root E:/FPGA_Sim/fa303_probe_new
```

默认外部依赖是用户的资料包、本机TD 6.2、ModelSim、PowerShell 7。它们的路径可以用`--pack`、`--td-root`、`--modelsim`、`--powershell`覆盖。不会安装资料包旧TD或替换许可证。

下一步是验证新16位SDRAM控制器与缓存适配，然后确定HDMI扩展硬件，再做完整链路回归和板级实现。当前不能承诺新平台整机资源、时序或板测通过。
