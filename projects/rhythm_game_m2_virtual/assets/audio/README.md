# TEST / DEMO音频入口

TEST：`test/`说明与`m2v_pcm_sequence`旧四音符测试合成器，仅测试/冒烟使用。
DEMO：`demo_song_01/`原始master、raw、preview、mono PCM及生成/QC/转换记录；M2正常PLAY完整消费1,920,000样本，按实际PCM sample position调度chart，不再8.4秒结束。音频文件和转换hash沿用M1，没有覆盖master或再生成歌曲。

板级LBA8192，48kHz mono signed16 little-endian、3,840,000 bytes。正式歌曲的人工审听/显示器音画延迟仍待核收，技术解码QC不替代审听。
