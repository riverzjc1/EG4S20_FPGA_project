create_clock -name game_clk -period 20 [get_ports {game_clk}]
create_clock -name pix_clk -period 40 [get_ports {pix_clk}]
# No I/O contract or broad false-path exceptions: diagnostic only.
