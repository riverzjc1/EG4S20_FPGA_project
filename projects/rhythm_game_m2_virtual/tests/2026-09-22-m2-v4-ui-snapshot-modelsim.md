# M2-V4 游戏域/像素域 UI 快照 CDC 回归（ModelSim）

- 日期：2026-09-22
- 仿真目录：`C:\Users\sanduo\AppData\Local\Temp\rhythm_m2v_snapshot_20260922`
- 时钟：源域 50 MHz，像素域 25 MHz。

## 结果

ModelSim 编译、仿真均为 `Errors: 0, Warnings: 0`：

```text
PASS: M2-V4 source/pixel CDC snapshot updates only on explicit request
```

第一次像素域请求正确获得 `PLAY` 状态及 `time=1234, P/G/M/combo=2/1/0/3`。随后源域全部
修改为 `RESULT` 及另一组统计量；未请求时像素域快照保持原值，再次请求后才整体更新。

该模型验证的是控制/统计数据的 coherent snapshot，不是视频像素数据 CDC；BMP 帧缓存仍由
官方顶层的异步 FIFO/SDRAM 接口负责。

## M1 联调补充

`tb_m2v_m1_snapshot_integration.v` 随后以 M1 的真实 `rhythm_game_core` 取代手填源数据。
它注入三次命中及一次漏按，得到 `P/G/M = 2/1/1`、`max_combo = 3`；结束后请求快照，
像素域收到 `RESULT` 与相同的 P/G/M。ModelSim 输出：

```text
PASS: M2-V4 M1 judgement -> coherent pixel snapshot: P=2 G=1 M=1
```
