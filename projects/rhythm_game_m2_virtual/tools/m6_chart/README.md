# M6：电脑改谱 → UART 上传 → 板上直接玩

第一次先下载M6 bit，之后每次换谱只走UART。音乐、TF资源和19号正式双曲不需要改。CUSTOM为一个1024-note易失槽，metadata选择Song01/02；内置84/226谱永远保留。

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

## 上传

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

会接收完整谱再ABRT，显示ABORTED，原槽保持。ACK丢失/commit后断线可能已经提交，工具不会假称失败后必为旧谱，重新`status`核对generation。无需重新上电；重新上电/复位会清空CUSTOM，再上传即可。PROGRAM_SRAM配置断电也会丢失，沿项目现有下载方式恢复bit；本轮不写Flash。

三张快速核收谱：CUSTOM-A（Song01四个慢单点，2/4/6/8s），CUSTOM-B（Song01十六点，八组双键和弦，明显区别正式84点），CUSTOM-STRESS（Song02的1024点，85ms全局/340ms同lane间隔）。

```powershell
& $py chart_cli.py compile examples/CUSTOM-B.csv --song 0 -o CUSTOM-B.m6
& $py chart_cli.py compile examples/CUSTOM-STRESS.csv --song 1 -o CUSTOM-STRESS.m6
```

## 现有五曲候选包

已读用户提供的`E:/AI_codex_workspace/AIGC/song03-07-fpga-playable-pack-v02.zip`。五首各有60点双键及120点四键、PCM/TF替换资源，无MIDI。`sample-index-chart.csv`列可直接被本工具读取，但它们对应自己的PCM，不能冒充现有Song01/02的同步谱。Song04/05还有100s长度，超出当前90s槽会拒绝。包的部分LBA与19号当前动画区域重叠，不能照旧包写卡表覆盖本轮正式媒体。扩成多歌曲/动态音乐包需独立阶段，不属于M6换谱阻塞项。

协议/硬件接口详见仓库`docs/M6_动态谱面设计与协议.md`。依赖API依据：[Mido MIDI files](https://mido.readthedocs.io/en/stable/files/midi.html)、[pySerial API](https://pyserial.readthedocs.io/en/latest/pyserial_api.html)。
