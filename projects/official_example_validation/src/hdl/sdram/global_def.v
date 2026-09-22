// lab_ex5 SDRAM geometry, with explicit parentheses for nested macro arithmetic.
// Without parentheses 64000000 / 1000000000 / 125000000 / 2**11 becomes 0.
// This is a candidate overlay for isolated validation; the vendor files stay intact.
`define DATA_WIDTH 32
`define ADDR_WIDTH 21
`define DM_WIDTH 4
`define ROW_WIDTH 11
`define BA_WIDTH 2
`define SDR_CLK_PERIOD (1000000000 / 125000000)
`define SELF_REFRESH_INTERVAL (64000000 / `SDR_CLK_PERIOD / (2**(`ROW_WIDTH)))
