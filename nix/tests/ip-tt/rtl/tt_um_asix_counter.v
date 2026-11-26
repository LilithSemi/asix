module tt_um_asix_counter (
  input  [7:0] ui_in,
  output [7:0] uo_out,
  input  [7:0] uio_in,
  output [7:0] uio_out,
  output [7:0] uio_oe,
  input        ena,
  input        clk,
  input        rst_n
);
  reg [7:0] cnt;

  always @(posedge clk or negedge rst_n)
    if (!rst_n) cnt <= 8'd0;
    else if (ena) cnt <= cnt + 8'd1;

  assign uo_out = cnt;
  assign uio_out = 8'd0;
  assign uio_oe = 8'd0;
endmodule
