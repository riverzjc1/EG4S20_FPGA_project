# M2-V5 虚拟功能顶层回归（ModelSim）

- 日期：2026-09-22
- 顶层：`m2v_virtual_top`
- 仿真：`tb_m2v_virtual_top` 使用 `INTRO_MS=4`、`GAME_CLK_HZ=1000` 加速菜单/单局状态机；
  M2-V3 单独验证默认 50 MHz 的 48 kHz 精确采样间隔。

## 覆盖与结果

```text
TITLE -> SELECT -> PLAY -> PAUSE -> PLAY -> RESULT
```

ModelSim 编译和仿真均为 `Errors: 0, Warnings: 0`：

```text
PASS: M2-V5 virtual top title/select/play/pause/result, M1 HUD and PCM lifecycle
```

验证点：

- M1 三次按键命中被传到 PLAY 的像素域 P/G/M 快照；
- PAUSE 期间游戏时间与 PCM 帧计数均保持不变；
- 最终 RESULT 快照为 P/G/M=`2/1/1`；
- PLAY 期间出现 PCM 帧；合成像素没有 X。

这仍是功能级顶层。行为级 SDRAM 预装载、手动帧起始请求和加速时基不替代真实 SD、
SDRAM、视频 PLL、HDMI TMDS、HDMI ACR/I2S 接口或固化启动测试。
