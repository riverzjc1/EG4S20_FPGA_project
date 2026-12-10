# FPGA 工程与电脑工具

当前源码为 2026-11-10 最终提交版本，包含四键音游、HDMI 音画、TF 曲库与钢琴功能。顶层 `m2v_board_smoke_top`，TD 工程为 [`project/td_project/board_smoke.prj`](project/td_project/board_smoke.prj)。目录名沿用原项目名称。

- [运行、构建与仿真](../../docs/reproduce.md)
- [外设接线](../../docs/hardware.md)
- [编谱工具](tools/m6_chart/README.md)
- [最终提交的资源和时序记录](tests/)

`project/` 的 HDL、ROM、约束和 Tcl 保持提交快照；`validation/` 保留相关测试，入口增加 TD 安装路径参数以便迁移。运行载荷从 [Release](https://github.com/riverzjc1/EG4S20_FPGA_project/releases/tag/repro-20261210) 解压合并，`tf_card/regions.json` 是固件配套数据的哈希清单。
