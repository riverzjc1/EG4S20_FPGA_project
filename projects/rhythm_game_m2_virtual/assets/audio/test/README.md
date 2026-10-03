TEST 音频唯一 RTL 入口：src/hdl/m2v_pcm_sequence.v 的四音方波。默认 EXTERNAL_PCM=0 / FORMAL_MEDIA=0 供原有回归使用；不删除，不复制一套音符 ROM。正式板级 FORMAL_MEDIA=1 只保留其 48kHz fractional sample_tick 作为游戏时间基，输出样本使用 ../demo_song_01。
