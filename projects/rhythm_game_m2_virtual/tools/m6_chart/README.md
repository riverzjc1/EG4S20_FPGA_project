# M6：20 首 TF 曲库、可编辑谱与 UART 即时上传

22号曲库／显示资源化已完成软件全量回归、真实媒体仿真、routed及实板核收；Flash写入和回读校验通过。TF FAIL误报修正已由负责人复测通过。正式bit和恢复包见 `E:/FPGA_Sim/library_delivery_20261005_01`。

22号曲库版支持总计20首：Song01/02固定保留，Song03..20由TF有效曲包自动出现，删除自动隐藏。KEY1上一首、KEY4下一首、KEY2游戏、KEY3欣赏；沿用当前两张卡片，不为每首歌增加一张硬件UI。每首1..1024音符，48kHz/16-bit/mono音乐最多120秒；当前只支持四键Tap。旧CUSTOM作为额外换谱入口（不占20首歌曲名额），UART仍用于给内置双曲临时换谱。

SELECT中的CUSTOM是给Song01/02换谱的额外入口；卡片下方数字是该谱的音符总数。当前验收卡的CUSTOM-A显示4，对应Song01第2、4、6、8秒各一个音符。Song03/04当前各显示60。

TF FAIL表示检测到本系统曲包损坏或读取失败；若另一bank有合法旧版本，仍可回退播放。未使用bank中的无关旧数据应直接忽略，此误报修正已通过完整自动回归和负责人实板复验。

先把曲库版程序固化一次。之后通过读卡器添加/更新/删除曲包，断电将TF插回板上即可，无需每首重新综合或烧bit。21及更早bit不会自动识别新增歌曲。

## 导入 Song03、Song04（音乐和谱面）

先按下方说明配置Python。管理员PowerShell，在工具目录运行：

```powershell
& $py chart_cli.py song-plan --pack E:/AI_codex_workspace/AIGC/song03-07-fpga-playable-pack-v02.zip --songs 3 4
& $py chart_cli.py song-import --pack E:/AI_codex_workspace/AIGC/song03-07-fpga-playable-pack-v02.zip --songs 3 4 --drive G: --backup E:/FPGA_Sim/my_new_song_backup
& $py chart_cli.py song-status --drive G:
# 删除指定的新增歌曲，保留其他歌曲；备份目录必须是新目录。
& $py chart_cli.py song-delete --songs 3 --drive G: --backup E:/FPGA_Sim/my_new_delete_backup
```

歌曲ID决定独立槽位。第一次添加出现在菜单，重复导入同ID只更新该槽。当前五曲包导入默认60颗KEY1/KEY4谱；120颗四键候选仍保留在原包。本工具忽略候选包旧地址，音乐/谱统一重定位到128MiB之后；不使用原“第二槽替换”header，不覆盖正式Song01/02、背景或CUSTOM。双bank staging→完整PCM/谱面回读→commit；每首独立提交，批量中途失败时已成功的一首保留，失败的一首保持旧版。

## 自己添加一首歌

准备48kHz、16-bit、单声道WAV或裸PCM，和下方CSV。选择空的Song03..20 ID，例如20：

```powershell
& $py chart_cli.py song-build --audio my_song.wav --chart draft.csv --song 20 --title "My song" -o my_song20.zip
& $py chart_cli.py song-plan --pack my_song20.zip --songs 20
& $py chart_cli.py song-import --pack my_song20.zip --songs 20 --drive G: --backup E:/FPGA_Sim/my_new_song20_backup
```

不自动重采样WAV；先按要求转换音频。菜单当前显示稳定英文字样SONG03..20，title保存在PC包中。超过90秒的MIDI初稿可指定实际时长，例如`midi my.mid --song 1 --duration-seconds 100 -o draft.csv`，编辑后直接用`song-build`与对应音乐打包。`--song 1`在该命令中只是原格式映射，不表示覆盖内置Song02。最后300ms不放Tap，便于完整结算。

若只需修改Song01/02的谱，继续使用下方原M6的compile/tf-import。CUSTOM切换到另一首TF新增曲后，共用谱RAM会被重新装入；再次进入CUSTOM恢复TF版本，临时UART版本应另存TF才能跨这种切换保留。

以下21号操作作为CUSTOM换谱接口继续保留；22号进入CUSTOM的方式改为KEY1/KEY4选到CUSTOM，取消原KEY1开关切换。

21号 TF 版本：程序一次性用 Program Flash 固化，CUSTOM 保存到 TF，断电后仍可玩；内置 Song01/Song02 的84/226谱及音乐、美术保持。一个 CUSTOM 槽，最多1024音符，绑定现有 Song01 或 Song02。20号保留为 UART 易失版本。

Windows PowerShell，在本目录运行（需要Python 3）：

```powershell
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
$py = '.\.venv\Scripts\python.exe'
```

## 编辑、查看、编译

用文本编辑器/Excel修改CSV。lane=0/1/2/3对应KEY1/2/3/4；同一时间不同lane是和弦。

```csv
time_ms,lane
2000,0
4000,1
6000,2
8000,3
```

也支持`sample_position,lane`、已有包的`sample_index,lane`（48kHz，无损保留sample），以及空格分列文本。`#`开头为注释；可附第三列`flags`，当前必须0。事件按时间排序，同lane时间严格递增；总数1..1024。歌曲末尾留300ms完成MISS。编译主动拒绝坏谱，不悄悄排序/截断人工谱。

```powershell
& $py chart_cli.py inspect examples/CUSTOM-A.csv --song 0
& $py chart_cli.py compile examples/CUSTOM-A.csv --song 0 -o CUSTOM-A.m6
```

`--song 0`为Song01(40s)，`--song 1`为Song02(90s)。inspect统计总数、lane分布、和弦、最短onset/同lane间隔和每秒高密度区域。

## MIDI初稿

```powershell
& $py chart_cli.py midi my.mid --song 1 -o draft.csv --offset-ms 0 --min-onset-ms 60 --min-lane-ms 150 --max-chord 4
& $py chart_cli.py inspect draft.csv --song 1
# 编辑draft.csv，再编译：
& $py chart_cli.py compile draft.csv --song 1 -o draft.m6
```

支持普通type0/1 PPQN MIDI，包括多轨和tempo变化；note_on velocity>0产生Tap，默认跳过鼓channel10（可`--include-drums`）。pitch映射`(pitch-60)%4`，和弦冲突借用空闲lane，限制和弦/过密onset/同lane间距/歌曲时长/1024容量，逐项报告丢弃数量；输出CSV和`.stats.json`。这是初稿，需要手工听歌校准。MIDI不能改变板上PCM；`--offset-ms`用于与现有音乐对齐，不保证任意MIDI与Song01/02匹配。type2/SMPTE先转换，Hold不在本轮。

## TF 保存、删谱与断电换卡（推荐）

TF 是当前工程的原始扇区卡，不能把 CSV 拖进去，也不要格式化。通过读卡器接电脑，管理员 PowerShell 运行（当前工具只接受已核对的项目卡：G: / PhysicalDrive2 / USB / serial121220160204 / 15931539456B；换卡需重新核对）：

```powershell
& $py chart_cli.py tf-status --drive G:
& $py chart_cli.py tf-import CUSTOM-A.m6 --drive G: --backup before-A.bin
& $py chart_cli.py tf-delete --drive G: --backup before-delete.bin
```

每次写入指定一个**新的备份文件名**。工具锁卷、核对实际磁盘身份，只写 LBA131072..131103（64MiB之后的16KiB）；保存前备份该区，逐份写入／刷新／回读，最后提交标记，并核对前64MiB的音乐／背景字节未变。成功返回 SAVED／DELETED。写入中断、超长、坏CRC、坏事件或半包拒绝；开机优先选最新完整记录，损坏新记录回退旧记录。删除使用带CRC的空槽记录，避免旧谱复活。

安全退出读卡器；板子断电后插回TF、接HDMI，再上电。固化的21号会自动读取 CUSTOM，KEY2 进入SELECT，再KEY2开始。KEY1切内置／CUSTOM，KEY4换Song01/02。删除后仅剩内置谱。板端目前只读 TF，**不会写卡**；换卡／更新／删谱后要重新上电或SW1复位才能重读。

没有实际卡时可用镜像验证同一流程（镜像至少64MiB+16KiB）：

```powershell
& $py chart_cli.py tf-import CUSTOM-A.m6 --image tf.img --backup image-before.bin
& $py chart_cli.py tf-status --image tf.img
& $py chart_cli.py tf-delete --image tf.img --backup image-before-delete.bin
```

这些命令只处理谱面，不上传PCM或新增Song03–07。无需重新综合、生成bit或重写音乐区；首次固化21号后，日常只改TF谱面保留区。

## UART 即时上传（可选，掉电恢复 TF）

板卡上电并连接**Type-C USB-UART（CH340）**，另保留原USB-B下载/供电连接。留在SELECT，关闭其他占用COM口的串口工具。

```powershell
& $py chart_cli.py ports
& $py chart_cli.py status --port COM5
& $py chart_cli.py upload CUSTOM-A.m6 --port COM5
```

把COM5换成`ports`实际列出的CH340。115200、8N1，无流控。成功必须打印`COMMITTED`并核对板端返回notes/song/generation，程序会再query确认，不能以write成功为准。全满包6164B，纯线传输约0.54s，另有ACK/串口开销。

上传后自动选中CUSTOM，KEY2开始。22号SELECT用KEY1/KEY4选内置曲、TF曲或CUSTOM；21号仍是KEY4换Song01/02、KEY1切内置/CUSTOM。KEY3 LISTEN、SW2 Pause、SW3 Live Auto、RESULT KEY2回SELECT/再开始都保留。上传时暂时锁住开始/换曲，当前冻结的SELECT界面在接收/验证时显示TF LOAD，失败显示TF FAIL，成功后显示谱面音符数；WAIT/RX/READY/OK/FAIL/ABORT可由上位机回包与状态查询区分；SW6拨到数码管，电气digit4同时为0等待/1接收/2已验证/3成功/4失败/5取消，其他自检位保持原义。

坏包/断线/CRC/超时不会替换旧CUSTOM；内置谱一直可选。中途取消可停止发送，板端2秒超时释放。正常取消验证可运行：

```powershell
& $py chart_cli.py upload CUSTOM-A.m6 --port COM5 --abort
```

会接收完整谱再ABRT，显示ABORTED，原槽保持。ACK丢失/commit后断线可能已经提交，工具不会假称失败后必为旧谱，重新`status`核对generation。UART换谱无需重新上电，但COMMITTED只表示RAM提交，不写TF；复位／掉电会恢复TF中的谱。需要断电换HDMI线时使用上面的tf-import。PROGRAM_SRAM配置断电会丢失，冷启动要先Program Flash固化所用版本（22号曲库或21号单CUSTOM）并Verify Flash。

三张快速核收谱：CUSTOM-A（Song01四个慢单点，2/4/6/8s），CUSTOM-B（Song01十六点，八组双键和弦，明显区别正式84点），CUSTOM-STRESS（Song02的1024点，85ms全局/340ms同lane间隔）。

```powershell
& $py chart_cli.py compile examples/CUSTOM-B.csv --song 0 -o CUSTOM-B.m6
& $py chart_cli.py compile examples/CUSTOM-STRESS.csv --song 1 -o CUSTOM-STRESS.m6
```

## 现有五曲候选包

已读用户提供的`E:/AI_codex_workspace/AIGC/song03-07-fpga-playable-pack-v02.zip`。五首各有60点双键及120点四键、PCM/TF替换资源，无MIDI。`sample-index-chart.csv`列可直接读取，但必须与各自PCM配对，不能当作Song01/02的同步谱。当前`song-import`将它们重定位到独立03..20槽，支持100秒曲，不采用原包的第二槽替换地址。本机实卡03/04音乐与默认60点谱已导入并完整回读，内置媒体及CUSTOM未改。22号的新显示路径及冷启动游玩已完成实板核收；下方Visual Event扩展属于另一个尚待核收的候选。

TF记录格式、验证与恢复见仓库 `docs/M6TF_TF持久谱与删谱_2026-10-05.md`；原UART帧格式详见 `docs/M6_动态谱面设计与协议.md`。依赖API依据：[Mido MIDI files](https://mido.readthedocs.io/en/stable/files/midi.html)、[pySerial API](https://pyserial.readthedocs.io/en/latest/pyserial_api.html)。

写真实TF前还必须匹配历史已核对的前64MiB媒体SHA256：`f275798577793b9432d87c85ca9f0996cfb9494214d32719d81cd8d3d6dbc91f`。USB序列号标识读卡器，因此不能单靠它识别插入的卡；媒体不符会在任何写入前拒绝。以后更换媒体包时应重新核对这一固定基线，不能直接关闭检查。


## Visual Event 23号功能版本

正式22号继续可用；下列TF v3包需要Visual Event固件，22号不会显示v3曲目。新固件默认隐藏独立CUSTOM和SELECT音符数，保留TF LOAD/FAIL，曲包中的谱面仍正常判定。开发用UART/CUSTOM协议保留，但隐藏后不作为普通菜单入口。

事件CSV例子（48kHz时间线；mode可选PLAY/LISTEN/BOTH）：

```csv
time_ms,type,arg0,mode
0,BG_SET,0,BOTH
12000,BG_SET,1,BOTH
18000,BLACKOUT,1,BOTH
19000,BLACKOUT,0,BOTH
24000,BG_SET,2,BOTH
32000,WAVE,400,BOTH
```

```powershell
& $py chart_cli.py event-compile events.csv --samples 4800000 --images 3 -o EVENT.DAT
& $py chart_cli.py event-inspect EVENT.DAT --samples 4800000 --images 3
& $py chart_cli.py song-build --song 5 --title "Song05 visual" --audio audio.pcm --chart chart.csv --modes play listen --events events.csv --image bg0.png --image bg1.png --image bg2.png -o song05.zip
& $py chart_cli.py song-plan --pack song05.zip --songs 5
```

随后复用上文的`song-import`，完整stage/校验/commit流程不变。LISTEN-only使用`--modes listen`并省略`--chart`。最多128事件、5张背景，整个单bank仍限16MiB；实际可容纳图片数量取决于PCM长度。BLACKOUT只黑背景；SPECTRUM_MODE参数0原样/1隐藏/2整体能量；WAVE参数1..2000毫秒。Pause冻结，Result/回SELECT清零，Replay从头执行。

BG_SET按sample请求换图；SPI读整张BMP并完成消隐提交需要时间，图像间隔应预留余量。PC会预编译尺寸/格式，板上不缩放、不实时排版。演示包使用空Song05，不覆盖已验收Song03/04。本机空Song05已导入此演示并完整回读，Visual候选已Program Flash/Verify通过；23号功能bit已与实测候选同字节归档，负责人确认PLAY/LISTEN等功能正常；特效观感按要求留待后期改进。
