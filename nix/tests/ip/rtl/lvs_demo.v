module lvs_demo (
  input        clk,
  input        rst_n,
  input        we,
  input  [5:0] addr,
  input  [7:0] din,
  output [7:0] dout,
  output [7:0] count
);
  reg [7:0] cnt;

  always @(posedge clk or negedge rst_n)
    if (!rst_n) cnt <= 8'd0;
    else cnt <= cnt + 8'd1;

  assign count = cnt;

`ifdef NO_SRAM
  assign dout = din;
`else
  gf180mcu_fd_ip_sram__sram64x8m8wm1 u_sram (
    .CLK(clk),
    .CEN(1'b0),
    .GWEN(~we),
    .WEN({8{~we}}),
    .A(addr),
    .D(din),
    .Q(dout),
    .VDD(),
    .VSS()
  );
`endif
endmodule
