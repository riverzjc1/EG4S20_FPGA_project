# M1 最小音游原型

本目录保存可独立仿真的 M1 RTL 原型，而非板级 HDMI 顶层工程。

## 已验证范围

- 固定四键谱面、PERFECT/GOOD/MISS 判定、连击统计。
- 动态游戏画面模型与 HUD 组合渲染。
- 简单 8-bit PCM 节拍音源模型。
- testbench 断言 `PERFECT=2`、`GOOD=1`、`MISS=1`、最大连击为 `3`，并导出一帧 BMP/PPM 和 WAV 供人工查看。

当前视觉采用四轨下落式，只是 M1 原型表现形式；后续玩法在保持判定、画面与音频接口边界的前提下可替换。

## 目录

- `src/hdl/`：游戏判定、画面渲染、音频示例 RTL。
- `src/sim/`：ModelSim testbench 与 `run.do`。
- `docs/`：仿真范围、验收条件与产物说明。

## 运行

ModelSim/TD 不能使用中文路径。将 `src/` 临时复制到纯英文路径（例如 `E:\FPGA_Sim\rhythm_game_mvp\src`），在 `src/sim/` 中执行 `vsim -c -do run.do`。仿真生成的 `work/`、日志、波形和 `artifacts/` 均为本地生成物，不提交版本库。

## 边界

M1 尚未包含 TF/BMP 读取、SDRAM 帧缓存、HDMI 时序/IP、48 kHz HDMI 音频、约束和板级验证。这些属于选题一基础链路与后续板级集成工作，不能由本目录的仿真结果替代。
