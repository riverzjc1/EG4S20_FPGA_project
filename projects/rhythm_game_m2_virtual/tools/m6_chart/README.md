# M6：电脑改谱 → TF 保存／UART 即时上传 → 板上直接玩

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

上传后自动选中目标歌曲及CUSTOM，KEY2开始。SELECT原KEY4换Song01/02；在CUSTOM所属曲用KEY1切换内置/CUSTOM，当前行显示CUSTOM及notes。KEY3 LISTEN、SW2 Pause、SW3 Live Auto、RESULT KEY2回SELECT/再开始都保留。上传时暂时锁住开始/换曲，SELECT显示UART WAIT/RX/READY/OK/FAIL/ABORT；SW6拨到数码管，电气digit4同时为0等待/1接收/2已验证/3成功/4失败/5取消，其他自检位保持原义。

坏包/断线/CRC/超时不会替换旧CUSTOM；内置谱一直可选。中途取消可停止发送，板端2秒超时释放。正常取消验证可运行：

```powershell
& $py chart_cli.py upload CUSTOM-A.m6 --port COM5 --abort
```

会接收完整谱再ABRT，显示ABORTED，原槽保持。ACK丢失/commit后断线可能已经提交，工具不会假称失败后必为旧谱，重新`status`核对generation。UART换谱无需重新上电，但COMMITTED只表示RAM提交，不写TF；复位／掉电会恢复TF中的谱。需要断电换HDMI线时使用上面的tf-import。PROGRAM_SRAM配置断电会丢失，冷启动要先Program Flash固化21号并Verify Flash。

三张快速核收谱：CUSTOM-A（Song01四个慢单点，2/4/6/8s），CUSTOM-B（Song01十六点，八组双键和弦，明显区别正式84点），CUSTOM-STRESS（Song02的1024点，85ms全局/340ms同lane间隔）。

```powershell
& $py chart_cli.py compile examples/CUSTOM-B.csv --song 0 -o CUSTOM-B.m6
& $py chart_cli.py compile examples/CUSTOM-STRESS.csv --song 1 -o CUSTOM-STRESS.m6
```

## 现有五曲候选包

已读用户提供的`E:/AI_codex_workspace/AIGC/song03-07-fpga-playable-pack-v02.zip`。五首各有60点双键及120点四键、PCM/TF替换资源，无MIDI。`sample-index-chart.csv`列可直接被本工具读取，但它们对应自己的PCM，不能冒充现有Song01/02的同步谱。Song04/05还有100s长度，超出当前90s槽会拒绝。包的部分LBA与19号当前动画区域重叠，不能照旧包写卡表覆盖本轮正式媒体。扩成多歌曲/动态音乐包需独立阶段，不属于M6换谱阻塞项。

TF记录格式、验证与恢复见仓库 `docs/M6TF_TF持久谱与删谱_2026-10-05.md`；原UART帧格式详见 `docs/M6_动态谱面设计与协议.md`。依赖API依据：[Mido MIDI files](https://mido.readthedocs.io/en/stable/files/midi.html)、[pySerial API](https://pyserial.readthedocs.io/en/latest/pyserial_api.html)。

写真实TF前还必须匹配历史已核对的前64MiB媒体SHA256：`f275798577793b9432d87c85ca9f0996cfb9494214d32719d81cd8d3d6dbc91f`。USB序列号标识读卡器，因此不能单靠它识别插入的卡；媒体不符会在任何写入前拒绝。以后更换媒体包时应重新核对这一固定基线，不能直接关闭检查。
