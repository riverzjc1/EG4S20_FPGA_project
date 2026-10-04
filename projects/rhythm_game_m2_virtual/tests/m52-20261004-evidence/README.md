# M5.2 验收证据

所有PASS均为本轮实际日志，不是推定。regression-summary.json列出具体结果；routed含最终STA/area、54输入hash核对与bit；tf保存已授权实卡7区写入/前64MiB完整回读。图像预览是实际RTL像素，音频byte顺序是仿真核对；不是实板录像或听觉验收。

注意s4_core的intro/menu使用3200样本真实Song01前缀协议fixture，验证源切换/仲裁/SDRAM/local64；正式192000 intro样本、三轮菜单和真实歌曲样本另由audio日志逐字节验证。dual/watch完整两曲四场已通过，但MENU_ENABLE=0兼容分支；新菜单分支由audio和s4_core验证。
