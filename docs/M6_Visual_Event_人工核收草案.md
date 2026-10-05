**23号功能核收已通过（2026-10-05）**：负责人已明确确认CUSTOM/数量隐藏、旧四首正常，以及Song05演出、Pause、Result、Replay正常；随后补充确认独立Song05 LISTEN音乐、演出及暂停恢复正常。23号按演出脚本功能版本归档；美术/特效观感仍待后期改进，Piano尚未实现。

# Visual Event 实板核收记录

**当前为已核收的23号功能版本。** 实测候选bit：`E:/FPGA_Sim/visual_event_review_20261005_01/download/TEST_ONLY_M6_VISUAL_EVENT.bit`；SHA256 `1c49ec9ae9a6b99e57b4cb304cb86e8a0460f6f91d33e9989cc7c740617c0a82`。routed LUT80.52%，setup +0.411ns/hold +0.030ns/TNS0。完整媒体功能断言通过；一处测试脚本警告的等价修正见设计与核收记录。候选Program Flash/Verify通过，TF空Song05已导入并完整回读；原03/04及CUSTOM保持，本文末尾已记录负责人PLAY/LISTEN等实板反馈。M6正式22号及恢复包仍有效。

## 准备

演示曲包：`E:/FPGA_Sim/visual_event_demo_01/song05-visual-demo.zip`。这是原Song05的完整100秒音乐和默认60-note谱，加三张背景与13个演出事件；导入空Song05，不替换Song01～04。现有22号不能识别TF v3，必须先使用经过软件核收的Visual Event板测固件。

上位机目录：`projects/rhythm_game_m2_virtual/tools/m6_chart`。先执行只读计划：

```powershell
$py = 'E:/FPGA_Sim/m6_venv/Scripts/python.exe'
& $py chart_cli.py song-plan --pack E:/FPGA_Sim/visual_event_demo_01/song05-visual-demo.zip --songs 5
```

计划应显示Song05、60 notes、4800000 samples，以及需要Visual Event固件。实际写卡仍用既有`song-import --drive <实际盘符> --backup <新备份目录>`；工具必须完成受保护媒体身份核对、旧bank备份、staging、完整回读及commit。本机G:项目卡已按此流程导入Song05 A bank、sequence1，回执及16MiB旧bank备份在`E:/FPGA_Sim/visual_event_card_20261005_01`。

## 上板观察

1. 先断电换线，按项目既有流程固化候选并Verify Flash，再断电换TF/HDMI。不要把只写SRAM当作断电可启动。
2. 冷启动进入SELECT：Song01～05应可达，空槽跳过。CUSTOM不再作为普通菜单项出现，曲名下的4/60等音符数隐藏；加载/故障反馈仍保留。
3. 先测Song01/02，再测Song03/04：背景、字体、音乐、Manual、SW3 Auto、Pause、Result及回SELECT后第二局与22号相同。
4. 选Song05，KEY2进入PLAY，先用SW3 Auto观察：开始读取背景0；约6秒请求背景1；12秒背景变黑而音符、判定和必要HUD仍可见；13秒恢复；14秒隐藏音乐频谱图形；16秒显示整体能量版本；19秒请求背景2；22秒恢复原频谱。3/9/16.5/24秒有波纹。
5. 背景请求需等待完整BMP读取和消隐切换，实际显示略晚于请求时间；应保持整帧，不应出现撕裂或音乐停顿。背景切换的延迟不是音频时间漂移。
6. 中途暂停：音乐、谱面和演出时间都冻结；继续后从原位置恢复。结束后进入Result，回SELECT再开一局，脚本从头执行。
7. 在Song05 SELECT按KEY3进入LISTEN：同一演出时间线仍工作，不产生PLAY分数。27秒另有只对LISTEN生效的波纹。
8. 再选回Song03/04，确认没有遗留黑屏、波纹或频谱隐藏状态。

## 留档与失败处理

记录候选bit SHA256、TF导入回执、显示器/音频输出路径，以及上述结果。若出现断音、花屏、旧曲变化或进入空模式，记录曲号/模式/大致秒数，保留当前卡和日志，先定位再发布。不要直接改验收结论。

冻结恢复包：`E:/FPGA_Sim/library_delivery_20261005_01`。正式22号bit SHA256为`75dbc7dc628fa002f0f55dc1019a5e8ab62a64cb75d781b5dbf946d6b44aaf68`。新Song05放在独立空槽，现有01～04数据不因演示导入而重写。撤销演示可按原`song-delete --songs 5`流程生成删除记录；保留备份后再操作。

## 负责人实板反馈（2026-10-05）

负责人已明确确认CUSTOM/数量隐藏、旧四首正常，以及Song05演出、Pause、Result、Replay正常；随后补充确认独立Song05 LISTEN音乐、演出及暂停恢复正常。23号按演出脚本功能版本归档；美术/特效观感仍待后期改进，Piano尚未实现。

负责人同时明确表示演出美术和特效观感不达预期，并要求留到后期修正。本轮记录为“功能已确认、效果质量待后续改进”，不继续扩展或重做美术。Piano目前尚未实现，只有接口审查，板上没有PIANO入口。

23号正式功能位流：[23_M6_VISUAL_EVENT.bit](../projects/rhythm_game_m2_virtual/tests/visual-event-evidence/23_M6_VISUAL_EVENT.bit)。恢复包：`E:/FPGA_Sim/visual_event_delivery_20261005_01`。
