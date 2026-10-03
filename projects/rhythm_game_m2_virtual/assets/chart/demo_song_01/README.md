# Demo Song 01 首版谱面

84 notes，48kHz实际PCM sample index为时间锚。lane0..3对应KEY1..4。`chart.csv`为可编辑源，`chart.mem`为仿真独立输入，`src/hdl/m2v_chart_rom.v`为正式FPGA编译产物。两键重音是同sample的两行。

`analysis.json`与`audio_onsets_chart.png`记录实际波形FFT正向谱通量及选中起音；没有按118BPM机械铺网格。谱面覆盖1.441333–37.171333秒，完整PCM40秒后结算，尾声留空。人工音乐语义/实机音画延迟仍待审听，不把波形分析当人工听审。

重新分析：`python projects/rhythm_game_m2_virtual/scripts/build_demo_chart.py`。手工修改CSV后：`python projects/rhythm_game_m2_virtual/scripts/build_demo_chart.py --compile-only`。

本曲游标每lane5 bit，最多31颗；同lane间隔>600ms避免原GOOD±300ms歧义，当前至少650ms；因此1秒预读只需当前/下一颗。超出限制须修改实现与测试，不能无声截断。全曲84颗均预读、全MISS与AUTO84PERFECT已有自动回归。
