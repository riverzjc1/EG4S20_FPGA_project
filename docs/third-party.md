# 第三方来源与使用说明

本仓库混合了自写逻辑、厂商 IP、模型和媒体，未设置覆盖全部内容的统一开源许可证。公开可见不代表所有文件都可任意商用；复用时请保留原文件的许可、署名和使用条件。

| 内容 | 来源 / 说明 |
| --- | --- |
| HDMI、SDRAM、PLL、FIFO 等 | 安路 HX4S20C 官方例程与 TD IP，含厂商加密 HDL；许可和工具授权依原厂条件 |
| `validation/models/IS42s32200.v` | 随官方参考工程使用的 SDRAM 仿真模型，保留文件头原始声明 |
| 钢琴采样与生成的 ROM | Alexander Holm，Salamander Grand Piano v3，CC BY 3.0 Unported；转换为单声道 24 kHz、裁剪/滤波/循环交叉淡化/归一化的 signed16 ROM |
| Python 依赖 | mido、pyserial、Pillow、packaging；各自许可随其软件包保留 |
| 音乐、谱面、背景等 | 当前 Release 保留比赛运行所需数据；未给整套媒体追加再授权，公开发布衍生媒体前请自行核对对应素材来源 |

钢琴采样的上游是 [sfzinstruments/SalamanderGrandPiano](https://github.com/sfzinstruments/SalamanderGrandPiano)，冻结修订 `3382bf9496bba2486f5ab0de55a264d1dfc38404`。保留了 [许可全文](../projects/rhythm_game_m2_virtual/licenses/piano-samples-LICENSE.txt) 和 [处理记录与哈希](../projects/rhythm_game_m2_virtual/licenses/piano-samples-manifest.json)。

本次整理以原提交包为来源，未重新编写厂商模块或改写其版权声明，也不将自行生成的固件视为厂商安装包的替代品。
