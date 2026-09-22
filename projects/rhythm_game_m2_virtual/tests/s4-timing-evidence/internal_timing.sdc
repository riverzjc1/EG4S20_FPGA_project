# Diagnostic timing only. External command/status and SD/HDMI board timing
# remain unqualified; missing I/O timing must be reported, not hidden.
create_clock -name game_clk -period 20 -waveform {0 10} [get_ports {clk}]
derive_clocks
rename_clock -name sd_clk -source [get_ports {clk}] -master_clock game_clk [get_pins {sys_pll_m0/pll_inst.clkc[0]}]
rename_clock -name mem_clk -source [get_ports {clk}] -master_clock game_clk [get_pins {sys_pll_m0/pll_inst.clkc[1]}]
rename_clock -name mem_shifted -source [get_ports {clk}] -master_clock game_clk [get_pins {sys_pll_m0/pll_inst.clkc[2]}]
rename_clock -name pix_clk -source [get_ports {clk}] -master_clock game_clk [get_pins {video_pll_m0/pll_inst.clkc[0]}]
rename_clock -name serial_clk -source [get_ports {clk}] -master_clock game_clk [get_pins {video_pll_m0/pll_inst.clkc[1]}]
# No broad asynchronous/exclusive/false-path exceptions are added.
