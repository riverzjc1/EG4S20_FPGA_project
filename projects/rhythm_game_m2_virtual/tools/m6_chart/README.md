# PC编谱与TF曲库工具

本目录用于编辑谱面、导入MIDI、生成曲包，并通过TF或串口更新资源。板卡操作及画面说明见包内技术文档；本目录集中说明电脑命令。

## 安装与入口

使用Python 3.12（Windows 64位）。在仓库根目录运行（也可先按复现指南下载 Release 的离线 wheels）：

    python -m pip install -r projects/rhythm_game_m2_virtual/tools/m6_chart/requirements.txt

离线安装：

    python -m pip install --no-index --find-links projects/rhythm_game_m2_virtual/python-wheels -r projects/rhythm_game_m2_virtual/tools/m6_chart/requirements.txt

再进入本目录：

    cd projects/rhythm_game_m2_virtual/tools/m6_chart
    python chart_cli.py --help

整张TF卡的安装入口在[复现指南](../../../../docs/reproduce.md)。本目录处理编谱和单曲更新。

## 编辑谱面与MIDI导入

CSV格式如下，lane为0、1、2、3，分别对应四个轨道；time_ms为毫秒：

    time_ms,lane
    2000,0
    4000,1
    6000,2
    8000,3

支持同一时刻的多轨和弦。编辑完成后检查并编译：

    python chart_cli.py inspect examples/CUSTOM-A.csv --song 0
    python chart_cli.py compile examples/CUSTOM-A.csv --song 0 -o CUSTOM-A.m6

MIDI可转换为可编辑CSV：

    python chart_cli.py midi my.mid --song 1 -o draft.csv --offset-ms 0 --min-onset-ms 60 --min-lane-ms 150 --max-chord 4
    python chart_cli.py inspect draft.csv --song 1

MIDI命令处理音符与时间，不会替换伴奏。转换后按配套音频校准谱面；音符数量上限1024，歌曲末尾留300ms完成结算。
上述--song 0/1是内置双曲格式的编号；曲库命令的--song使用实际曲目ID 3至20。

## 生成与检查单曲包

准备48kHz、16-bit、单声道WAV或PCM，并准备配套CSV：

    python chart_cli.py song-build --audio my_song.wav --chart draft.csv --song 19 --title "My song" -o my_song19.zip
    python chart_cli.py song-plan --pack my_song19.zip --songs 19

曲目1、2为内置曲目；曲目3至20各有独立槽位。当前运行媒体使用1、2、3、4、5、20。
已生成的90秒钢琴曲包、MIDI及四页谱位于`projects/rhythm_game_m2_virtual/media/piano`（Release 解压后）。

## 更新TF单曲

以下示例使用G盘，操作前按实际TF盘符修改，并将板卡断电后再取卡。
在管理员PowerShell中运行：

    python chart_cli.py song-status --drive G:
    python chart_cli.py song-import --pack my_song19.zip --songs 19 --drive G: --backup E:/TF_song19_backup
    python chart_cli.py song-status --drive G:

备份目录使用新目录。工具按staging、载荷校验、commit的顺序写入双bank，提交成功后新曲包生效。
真实TF写入入口保留作品专用卡的磁盘身份和媒体检查；换卡安装使用[复现指南](../../../../docs/reproduce.md)的整镜像流程。
TF采用固定扇区布局，CSV和曲包ZIP通过工具写入。

也可对电脑镜像操作，查看各子命令的--help选择--image参数。
删除指定新增曲目使用song-delete；内置谱的开发更新入口为tf-import/tf-delete/tf-status。

## 串口载谱

    python chart_cli.py ports
    python chart_cli.py status --port COM5
    python chart_cli.py upload CUSTOM-A.m6 --port COM5

按实际串口号修改。串口提交写入运行RAM；要保存到TF，请使用对应TF写入命令。
开发用CUSTOM/UART协议与普通菜单入口分开，菜单使用方式见技术文档。

## 视觉事件与辅助模块

visual_events.py：画面事件编译与检查，命令为event-compile和event-inspect。
song_library.py：曲包、20曲槽位及双bank管理。
tf_chart.py：TF中的开发谱面记录。
piano_data.py：钢琴音符数据。
menu_media.py：菜单素材。
tf_raw.ps1：原始扇区读写适配。

event-compile、song-build等命令均可加--help查看参数。

## 运行工具测试

在本目录运行：

    python -m unittest discover
