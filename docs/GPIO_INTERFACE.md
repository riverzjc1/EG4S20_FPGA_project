# HX4S20C 板卡接口说明 · GPIO 与外接按键接口

> 目标：为「四按键 FPGA 音游控制器」确定机械按键接入 FPGA 的物理引脚与电气接法。
> 结论基于 [R1]~[R10]（来源编号见 BOARD_SUMMARY.md 附录 A），并经交叉验证。
> 生成日期：2026-09-15

---

## 1. 推荐方案（J1 扩展口 · 外部 10 kΩ 上拉）

**决策依据**：用户选定 **J1（PCB 右侧，GPIOA）** + **外部 10 kΩ 上拉到 3.3 V**。

### 1.1 接线表（**这是最终交付给机械/线束设计的表**）

| Function | Connector | Connector Pin | FPGA Pin | Bank | Voltage | IO Standard | Notes |
|---|---|---|---|---|---|---|---|
| **KEY1** | J1 | **1** | **D14** | BANK1 | 3.3 V | LVCMOS33 | 网络名 `GPIOA_0`；默认 DRIVE=8 / PULL=NONE |
| **KEY2** | J1 | **2** | **G11** | BANK1 | 3.3 V | LVCMOS33 | 网络名 `GPIOA_1`；默认 DRIVE=8 / PULL=NONE |
| **KEY3** | J1 | **3** | **G12** | BANK1 | 3.3 V | LVCMOS33 | 网络名 `GPIOA_2`；默认 DRIVE=8 / PULL=NONE |
| **KEY4** | J1 | **4** | **F13** | BANK1 | 3.3 V | LVCMOS33 | 网络名 `GPIOA_3`；该脚资料标注支持 `PULLUP` 选项 |
| **GND** | J1 | **12** | — | — | 0 V | — | 板级 GND（另一 GND 在 pin 30） |
| **+3.3V**（上拉取电） | J1 | **29** | — | — | 3.3 V | — | 仅用于外部上拉电阻取电；**不可接 5 V** |
| *(预留)* | J1 | 11 | — | — | 5 V | — | `VCC5V`。**本方案不使用** |

**信号来源明细**
- `KEY1~KEY4` 的 Connector Pin ↔ FPGA Pin 对应关系：手册 J1 扩展口引脚分配表 [R3] p30；管脚映射表 [R2]
- Bank / Voltage / IO Standard：管脚映射表 [R2]；约束文件 [R1]；数据手册 BG256 引脚表 [R5] §6.4
- 校验：J1 第 1~4 脚在 [R2]、[R3]、[R5] **三源一致**

### 1.2 推荐接线（原理）

```
                        +3.3V  (J1 pin 29)
                          │
              ┌───────────┴───────────┐
              │       10 kΩ × 4      │      ← 上拉电阻，置于扩展口侧转接板
              └───┬───────┬───────┬───┘
                  │       │       │
   FPGA GPIO ◄────┴───────┴───────┴──────────── 机械按键（4 个）
   (J1 pin 1~4)      │       │       │
                    ┌┴┐     ┌┴┐     ┌┴┐   ┌┴┐
                    │ │KEY1 │ │KEY2 │ │KEY3│ │KEY4      按键另一端共接 GND
                    └┬┘     └┬┘     └┬┘   └┬┘
                     └───────┴───────┴─────┘
                             │
                            GND  (J1 pin 12)
```

**电平定义**
- 按键未按下 → GPIO = **HIGH（3.3 V，经 10 kΩ 上拉）**
- 按键按下 → GPIO = **LOW（被机械短路到 GND）**

此拓扑与板载 KEY1~KEY4 的已验证电路（10 kΩ 上拉 + 100 Ω 串阻 + 按下接地）一致 [R9]，额外说明见 §3。

### 1.3 为什么选这 4 个脚

| 选择标准 | 命中情况 |
|---|---|
| 同一个物理扩展接口 | ✅ 全部在 J1 |
| 相邻针脚 | ✅ J1 pin 1~4，物理上构成 2×2 方块，任意相邻脚中心距为一个标准针距 |
| 相同 IO Bank | ✅ 全部 BANK1 |
| 相同 IO 电压标准 | ✅ 全部 3.3 V / LVCMOS33 |
| 未被特殊硬件占用 | ✅ 反向查表：`D14/G11/G12/F13` 在全部 203 行管脚映射表中**各只出现 1 次**，仅出现在 J1，未被任何板载外设占用 [R2] |
| 无复用功能冲突 | ✅ 数据手册 BG256 引脚表中这 4 脚均**无 ADC / 配置 / JTAG / 时钟专用复用标注** [R5] §6.4 |
| 避开 BANK2 配置脚区 | ✅ BANK1 段完全避开 `PROGRAM_B(T2) / INIT_B(R3) / CSO_B(T3) / CCLK(R11)` 等配置脚 [R5] §6.4、[R4] §9.3 |

---

## 2. J1 扩展口完整引脚表（GPIOA）

**接口**：40 Pin DC3（原理图符号 `IDC40`）　**位置**：PCB 右侧长边　**电平**：3.3 V
**来源**：[R3] p30 J1 引脚分配表 + [R2]，二源逐条核对 **40 行全部一致**；BANK 经 [R5] §6.4 校验

| Pin | 信号名 | FPGA Pin | IO 站点 | Bank | 备注 |
|---|---|---|---|---|---|
| 1 | GPIOA_0 | **D14** | IO_L16P_1 | BANK1 | **KEY1** |
| 2 | GPIOA_1 | **G11** | IO_L13N_1 | BANK1 | **KEY2** |
| 3 | GPIOA_2 | **G12** | IO_L13P_1 | BANK1 | **KEY3** |
| 4 | GPIOA_3 | **F13** | IO_L12P_1 | BANK1 | **KEY4**；支持 PULLUP 选项 |
| 5 | GPIOA_4 | H13 | IO_L9P_1 | BANK1 | 空闲 |
| 6 | GPIOA_5 | H14 | IO_L3_1 | BANK1 | 空闲 |
| 7 | GPIOA_6 | J14 | IO_L2_1 | BANK1 | 空闲 |
| 8 | GPIOA_7 | J13 | IO_L9N_1 | BANK1 | 空闲；支持 PULLUP 选项 |
| 9 | GPIOA_8 | K12 | IO_L8P_GCLKIOL_3_1 | BANK1 | ⚠️ **GCLK 全局时钟输入脚** |
| 10 | GPIOA_9 | L14 | IO_L6P_1 | BANK1 | 空闲；支持 PULLUP 选项 |
| **11** | **VCC5V** | — | — | — | **5 V 电源。严禁用于 3.3 V 上拉取电** |
| **12** | **GND** | — | — | — | **推荐 GND 引线点** |
| 13 | GPIOA_10 | M14 | IO_L6N_1 | BANK1 | 空闲；支持 PULLUP 选项 |
| 14 | GPIOA_11 | P11 | IO_TE17N_2 | **BANK2** | ⚠️ 复用 **ADC_CH_3** |
| 15 | GPIOA_12 | L10 | IO_T8_2 | **BANK2** | ⚠️ 复用 **ADC_CH_2** |
| 16 | GPIOA_13 | M10 | IO_TE17P_2 | **BANK2** | ⚠️ 复用 **ADC_CH_1** |
| 17 | GPIOA_14 | D16 | IO_L16N_1 | BANK1 | 空闲；支持 PULLUP 选项 |
| 18 | GPIOA_15 | E15 | IO_L17N_1 | BANK1 | 空闲；支持 PULLUP 选项 |
| 19 | GPIOA_16 | F14 | IO_L12N_1 | BANK1 | 空闲；支持 PULLUP 选项 |
| 20 | GPIOA_17 | F15 | IO_L17P_1 | BANK1 | 空闲；支持 PULLUP 选项 |
| 21 | GPIOA_18 | G16 | IO_L18P_1 | BANK1 | 空闲；支持 PULLUP 选项 |
| 22 | GPIOA_19 | G14 | IO_L11N_1 | BANK1 | 空闲；支持 PULLUP 选项 |
| 23 | GPIOA_20 | K15 | IO_L7P_1 | BANK1 | 空闲；支持 PULLUP 选项 |
| 24 | GPIOA_21 | J16 | IO_L15P_1 | BANK1 | 空闲；支持 PULLUP 选项 |
| 25 | GPIOA_22 | H15 | IO_L11P_1 | BANK1 | 空闲；支持 PULLUP 选项 |
| 26 | GPIOA_23 | H16 | IO_L18N_1 | BANK1 | 空闲；支持 PULLUP 选项 |
| 27 | GPIOA_24 | K16 | IO_L15N_1 | BANK1 | 空闲；DRIVE=16/8 |
| 28 | GPIOA_25 | M16 | IO_L14N_1 | BANK1 | 空闲；支持 PULLUP 选项 |
| **29** | **3.3V** | — | — | — | **推荐上拉取电点** |
| **30** | **GND** | — | — | — | 备用 GND |
| 31 | GPIOA_26 | M15 | IO_L7N_1 | BANK1 | 空闲；DRIVE=16/8 |
| 32 | GPIOA_27 | L16 | IO_L14P_1 | BANK1 | 空闲；支持 PULLUP 选项 |
| 33 | GPIOA_28 | N16 | IO_L10N_1 | BANK1 | 空闲；支持 PULLUP 选项 |
| 34 | GPIOA_29 | N14 | IO_L10P_1 | BANK1 | 空闲；支持 PULLUP 选项 |
| 35 | GPIOA_30 | P16 | IO_L1P_1 | BANK1 | 空闲；支持 PULLUP 选项 |
| 36 | GPIOA_31 | P15 | IO_L1N_1 | BANK1 | 空闲 |
| 37 | GPIOA_32 | R16 | IO_TE19N_2 | **BANK2** | ⚠️ 复用 **ADC_CH_7** |
| 38 | GPIOA_33 | R15 | IO_TE15P_2 | **BANK2** | 空闲 |
| 39 | GPIOA_34 | T15 | IO_TE15N_2 | **BANK2** | 空闲 |
| 40 | GPIOA_35 | R14 | IO_TE16P_2 | **BANK2** | 空闲；支持 PULLUP 选项 |

**J1 的 BANK 分段**（重要，用于「同 Bank」约束）

| 引脚区段 | Bank |
|---|---|
| pin 1~10 | BANK1 |
| pin 11~12 | 电源 / GND |
| pin 13 | BANK1 |
| pin 14~16 | **BANK2**（3 个 ADC 复用脚） |
| pin 17~28 | BANK1 |
| pin 29~30 | 3.3 V / GND |
| pin 31~36 | BANK1 |
| pin 37~40 | **BANK2** |

---

## 3. 备选方案：J1 第 17/19/21/23 脚

若因线束走向希望 **4 个信号全部落在同一排（物理共线、成排走线）**，可用以下替代组合：

| Function | Connector | Connector Pin | FPGA Pin | Bank | 信号名 |
|---|---|---|---|---|---|
| KEY1 | J1 | 17 | D16 | BANK1 | GPIOA_14 |
| KEY2 | J1 | 19 | F14 | BANK1 | GPIOA_16 |
| KEY3 | J1 | 21 | G16 | BANK1 | GPIOA_18 |
| KEY4 | J1 | 23 | K15 | BANK1 | GPIOA_20 |
| GND | J1 | 12 或 30 | — | — | — |

**优点**：4 个信号在同一排连续、全部 BANK1、全部无复用、全部支持 PULLUP 选项。
**缺点**：与 GND（pin 12）的物理距离比主方案更远。

> 两个方案电气等价，**机械/线束设计可任选**。默认使用 §1.1 主方案。

---

## 4. J2 扩展口完整引脚表（GPIOB · 备用）

**位置**：PCB 左侧长边　**电平**：3.3 V　**来源**：[R3] p24~25 + [R2]

| Pin | 信号名 | FPGA Pin | Bank | 备注 |
|---|---|---|---|---|
| 1 | GPIOB_0 | P4 | BANK3 | |
| 2 | GPIOB_1 | N4 | BANK3 | |
| 3 | GPIOB_2 | N3 | BANK3 | |
| 4 | GPIOB_3 | M5 | BANK3 | |
| 5 | GPIOB_4 | M3 | BANK3 | |
| 6 | GPIOB_5 | M4 | BANK3 | |
| 7 | GPIOB_6 | L3 | BANK3 | |
| 8 | GPIOB_7 | J3 | BANK3 | ⚠️ GCLKIOR_5 时钟输入 |
| 9 | GPIOB_8 | J4 | BANK3 | ⚠️ GCLKIOR_4 时钟输入 |
| 10 | GPIOB_9 | H4 | BANK3 | ⚠️ GCLKIOR_1 时钟输入 |
| 11 | VCC5V | — | — | 5 V |
| 12 | GND | — | — | |
| 13 | GPIOB_10 | N1 | BANK3 | |
| 14 | GPIOB_11 | M2 | BANK3 | |
| 15 | GPIOB_12 | M1 | BANK3 | |
| 16 | GPIOB_13 | L1 | BANK3 | ⚠️ GCLKIOR_6 |
| 17 | GPIOB_14 | H2 | BANK3 | ⚠️ GCLKIOR_7 |
| 18 | GPIOB_15 | H1 | BANK3 | |
| 19 | GPIOB_16 | G1 | BANK3 | |
| 20 | GPIOB_17 | G3 | BANK3 | |
| 21 | GPIOB_18 | L4 | BANK3 | |
| 22 | GPIOB_19 | L5 | BANK3 | |
| 23 | GPIOB_20 | K6 | BANK3 | |
| 24 | GPIOB_21 | H3 | BANK3 | ⚠️ GCLKIOR_0 |
| 25 | GPIOB_22 | H5 | BANK3 | |
| 26 | GPIOB_23 | F3 | BANK3 | |
| 27 | GPIOB_24 | E2 | BANK3 | |
| 28 | GPIOB_25 | J11 | BANK1 | |
| 29 | 3.3V | — | — | |
| 30 | GND | — | — | |
| 31 | GPIOB_26 | J12 | BANK1 | ⚠️ GCLKIOL_2 |
| 32 | GPIOB_27 | K11 | BANK1 | |
| 33 | GPIOB_28 | K14 | BANK1 | ⚠️ GCLKIOL_4 |
| 34 | GPIOB_29 | L12 | BANK1 | |
| 35 | GPIOB_30 | M12 | BANK2 | ⚠️ 复用 **ADC_CH_4** |
| 36 | GPIOB_31 | M11 | BANK1 | |
| 37 | GPIOB_32 | N12 | BANK2 | ⚠️ 复用 D1 / **ADC_CH_5** |
| 38 | GPIOB_33 | P14 | BANK1 | |
| 39 | GPIOB_34 | P12 | BANK2 | ⚠️ 复用 D2 / **ADC_CH_6** |
| 40 | GPIOB_35 | R12 | BANK2 | |

> J2 的 BANK 分布比 J1 更分散（BANK3 → BANK1 → BANK2），且 GCLK 脚密集，**不推荐**作为四按键接入首选。

---

## 5. 电气约束与设计规则

### 5.1 电压
| 项 | 值 | 来源 |
|---|---|---|
| IO 电压 | 3.3 V | [R4] §4 |
| IOSTANDARD | `LVCMOS33` | [R1] 文件头 |
| 绝对最大输入 VIMAX | **3.7 V** | [R6] §4.4 |
| LVCMOS33 VIL | < 0.8 V | [R7] p4 |
| 5 V 耐受 | **否** | [R6] §4.4 |

### 5.2 上拉电阻
- 推荐 **10 kΩ**，上拉到 **J1 pin 29（3.3 V）**
- 按下时电流 ≈ 3.3 V / 10 kΩ = **0.33 mA**（每键）
- 4 键同时按下的静态电流 ≈ 1.32 mA，**远低于扩展口 3.3 V 引脚的电流能力上限**（该上限资料未给出 → 见 OPEN_QUESTIONS Q-05，建议实测或加去耦电容）

### 5.3 去抖
- 板载 47 Ω 串阻 [R8] 不能替代去抖
- **必须在 RTL 中实现按键去抖**（音游对按键响应一致性敏感）
- 建议：硬件端在每个按键两端并联 0.1 µF 电容（可选，非资料要求），RTL 端做 10~20 ms 计数去抖

### 5.4 保护
- 板载已有：47 Ω 串阻 + RClamp0524PA TVS（每 4 路一颗）[R8]
- 短排线（< 20 cm）可直接使用板载保护
- 长线缆建议按键端增加外部 TVS —— 通用工程实践，非资料结论

### 5.5 约束文件写法（供后续 RTL 阶段使用）

```tcl
# J1 扩展口四按键 —— 参考 [R1] 既有写法
set_pin_assignment { key[0] } { LOCATION = D14; IOSTANDARD = LVCMOS33; }
set_pin_assignment { key[1] } { LOCATION = G11; IOSTANDARD = LVCMOS33; }
set_pin_assignment { key[2] } { LOCATION = G12; IOSTANDARD = LVCMOS33; }
set_pin_assignment { key[3] } { LOCATION = F13; IOSTANDARD = LVCMOS33; }
```

> 语法以安路 TD 6.2.1 的 `.adc` 实际格式为准，需对照 [R1] 现有条目的确切写法。
> 本方案的按键使用**外部上拉**，故 `PULL` 保持默认（`PULL=NONE`），与 [R2] 记载一致。

---

## 6. 引脚方向与物理定位

| 项目 | 结论 | 来源 |
|---|---|---|
| J1 所在 PCB 边 | **右侧长边** | [R3] p21 图2-1 实物图 |
| 连接器朝向 | 垂直于 PCB 平面、**朝上（元件面）** | [R3] p21 图2-1 实物图 |
| 连接器形态 | 双排 40 位（2×20）DC3 座 | [R3] p21、[R8] `IDC40` 符号 |
| J1 第 1 脚物理位置 | ⚠️ **需实物确认** —— 手册描述自相矛盾 | 见 §7 |
| 40 芯座防呆缺口 | 实物照片与原理图符号均可见缺口 | [R3] p21、[R8] |

### 6.1 pin 1~4 的物理布局

40 Pin DC3（`IDC40`）为 2×20 双排标准排布，引脚号与物理位置的关系为：

```
        ┌──────────────────────────────┐
  排 A  │  1   3   5   7   9  ...  39  │   ← 奇数脚
  排 B  │  2   4   6   8  10  ...  40  │   ← 偶数脚
        └──────────────────────────────┘
           ↑
        pin 1 / 2 端（需实物确认方向）
```

因此 **KEY1~KEY4（pin 1~4）在物理上是一个 2×2 的紧凑方块**，任意两相邻脚中心距均为一个标准针距。

> **针距（pin pitch）数值**：资料仅标注为 `DC3` / `IDC40`，**未给出针距数值** → 见 OPEN_QUESTIONS Q-01。
> **禁止**由照片比例推算。

---

## 7. ⚠️ CONFLICT：第一脚方向

| 来源 | 原文 |
|---|---|
| [R3] p30 | 「根据实物的缺口方向，**J1 的第一脚在正方向左上 1** 为第一位号」 |
| [R3] p24 | 「根据实物的缺口方向，**J2 的第一脚在正方向右下 1** 为第一脚位号」 |
| [R3] p6 / p12 章标题 | 章标题写 `J2`、正文写 `J1`、图题写 `J2` —— 三者互相矛盾 |
| [R3] p21 图2-1 | 右侧标注 `JP1`、左侧标注 `JP2`，与原理图位号 `J1`/`J2` 命名不一致 |

**已确定**（三源一致，可放心使用）：

```
J1（原理图位号）= 实物图 "JP1" = GPIOA_0~35 = PCB 右侧长边
J2（原理图位号）= 实物图 "JP2" = GPIOB_0~35 = PCB 左侧长边
```

**未确定**：「正方向左上 / 右下」中的「正方向」未定义坐标系，**无法据此定位 pin 1**。

**❗ 上板前必须实物确认 pin 1 位置**（方法见 OPEN_QUESTIONS.md Q-02）。
**接反的后果**：按键映射错位（KEY1↔KEY2、KEY3↔KEY4 等），游戏手感与映射全错，但**不会烧板**（4 个脚电气属性完全相同）。
