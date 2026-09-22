# 网页试玩反馈 → M1 RTL 回归条目

> 状态：已落实到 M1 仿真原型；不是 HDMI、TF、SDRAM 或板级验证结论。

## 试玩结论

网页试玩确认四键下落式的可读性规则：音符由上向下抵达下方判定线；无论判定为 PERFECT、GOOD 或 MISS，音符都必须立即从待渲染集合中撤销。三类判定以不同颜色的短时反馈表达，而不是只让 PERFECT 有视觉反馈。

电脑键盘采用 `D/F/J/K` 仅用于网页模拟。FPGA 侧继续保持抽象的 `key_rise[3:0]` 输入：位 0~3 对应轨道 0~3，具体物理按键由顶层输入适配层完成映射。

## M1 RTL 接口

`rhythm_game_core` 新增：

- `note_active[3:0]`：每一位为 1 表示对应固定谱面音符尚待判定；P/G/M 任一结算都会清零该位。
- `judge_type`：`1=PERFECT`、`2=GOOD`、`3=MISS`。
- `judge_lane`：本次判定所属轨道。
- `judge_flash_ms`：判定反馈保持时间，当前为 180ms。

`rhythm_renderer` 接收以上信号；仅绘制 `note_active` 为 1 的音符，并在判定线附近给对应轨道绘制短时青色（PERFECT）、黄色（GOOD）或红色（MISS）反馈。

## 回归条件

`tb_rhythm_game_mvp.v` 断言：

1. `enable=0` 时游戏时间冻结，作为暂停行为的内核契约。
2. PERFECT、GOOD、MISS 都会立即清除对应的 `note_active` 位，并产出有效的判定反馈。
3. 渲染器在相同坐标上：有效音符显示音符色；撤销有效位后不再显示该音符。
4. 原有 P/G/M/最大连击结果保持 `2/1/1/3`。

## 边界

M1 仍是固定谱面、无板卡的 RTL 原型。M2 集成时需要把 `note_active` 与判定反馈做游戏域→像素域的帧级快照同步；不能把本仿真通过说成 HDMI 音频、TF/BMP、SDRAM 或上板成功。
