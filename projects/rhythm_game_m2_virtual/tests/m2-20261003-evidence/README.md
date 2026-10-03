# M2证据归档

`td-routed.timing/area`、`td-exceptions.timing`与`board-sources-sha256.csv`来自最终 `E:/FPGA_Sim/m2_board_routed_20261003_04`；42个实现输入与当前源码字节核对一致。bit/bitgen/manifest保留同一候选，M1未覆盖。

`m2-player/song`来自最终补充SW3保护边界/精确AUTO sample的07运行；`m2-ui/snapshot`来自06运行，RTL与最终routed版本一致。原S3七项来自最终04运行；正式SPI前缀来自最终M2参数02运行。生命周期、音频CDC故障压力、A2及M1 FIFO压力分别保留自己的源码hash和日志。

`*.png`（除`sw3_manual.png`）均为真实RTL输出或其理论全屏比例参考；`*_fullscreen_reference.png`与`contact_sheet.png`不是显示器实拍。RESULT示例数值是UI测试夹具设定。SW3页图是官方手册合并PDF第35页/印刷18页，映射C6、上1下0。

TF证据记录授权卡身份、写后全量读回和payload hash。原始8MiB备份在本轮外部恢复目录，不提交用户原卡内容。

`evidence-sha256.csv`核收本目录文件；完整设计与人工待办见 [M2报告](../../../../docs/M2_完整歌曲节奏闭环交付报告_2026-10-03.md)。
