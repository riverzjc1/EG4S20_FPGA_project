# FPGA-Keypad —— 四键打歌台（外壳 + PCB）

本目录归档 FPGA 音游作品的外置四键控制器设计与制造文件。**每一版一个子目录，不覆盖旧版**，便于追溯与对比。

| 版本 | 内容 | 状态 | 说明 |
|---|---|---|---|
| [`v001/`](v001/README.md) | `All_in_one.3mf` 一体结构件、`fastener_review_v001.blend`、嘉立创 EDA 工程 `ProPrj_FPGA-Keypad-v001.epro2` | 历史 | 早期一体式设计，外形 121.18 × 124.85 × 25.03 mm，孔位体系与 v002 不同 |
| [`v002/`](v002/README.md) | 键盘盒（开放支架 / 半封闭 / 全包三代）+ PCB 机械约定与制板 Gerber | **当前** | 94 × 28 mm PCB，四孔 86 × 20 mm，键距 19.05 mm；制板用 `v002/PCB/v011/pcb/*.zip`，外壳用 `v002/键盘盒/v009/mechanical/*.3mf` |

## 使用须知

- **v001 与 v002 的板框、孔位不一致，结构件与 PCB 不可混用。**
- 接线前先读 [`../docs/OPEN_QUESTIONS.md`](../docs/OPEN_QUESTIONS.md)：Q-02（J1 第 1 脚物理位置未定，含四步法实测流程）与 Q-09（原理图网络名 ≠ 手册脚位号，混用会锁错引脚）。
- 机械尺寸待实测项见 [`../docs/MECHANICAL_REQUIREMENTS.md`](../docs/MECHANICAL_REQUIREMENTS.md)。
- 本目录只放交付件与可编辑源；CAD 中间过程、渲染、工具缓存（内嵌 Python 库、`__pycache__`、EasyEDA API 转储等）不入版本库。

## 版本命名对照

本仓库的 `v001 / v002` 是**交付版本轴**；CAD 工作区内部另有迭代号（v007–v011），两者的对应关系写在 [`v002/README.md`](v002/README.md) 第 1 节。文件名中的 `v0xx` 一律指 CAD 迭代号。
