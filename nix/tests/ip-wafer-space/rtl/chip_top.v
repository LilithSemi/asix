// Pad ring around lvs_demo for the 0p5x0p5 slot. The pad set and the pad order
// follow the wafer.space project template. Power pads use the dvdd and dvss cells.
module chip_top (
  inout        clk_PAD,
  inout        rst_n_PAD,
  inout  [3:0] input_PAD,
  inout [37:0] bidir_PAD,
  inout  [3:0] analog_PAD
);
  wire clk, rst_n;
  wire we;
  wire [5:0] addr;
  wire [7:0] din;
  wire [7:0] dout;
  wire [7:0] count;
  wire [3:0] in_y;
  wire [37:0] bi_y;

  lvs_demo i_core (
    .clk(clk),
    .rst_n(rst_n),
    .we(we),
    .addr(addr),
    .din(din),
    .dout(dout),
    .count(count)
  );

  (* keep *) gf180mcu_fd_io__in_s clk_pad (.PAD(clk_PAD), .Y(clk), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__in_c rst_n_pad (.PAD(rst_n_PAD), .Y(rst_n), .PU(1'b0), .PD(1'b0));

  (* keep *) gf180mcu_fd_io__in_c input_pad_0 (.PAD(input_PAD[0]), .Y(in_y[0]), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__in_c input_pad_1 (.PAD(input_PAD[1]), .Y(in_y[1]), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__in_c input_pad_2 (.PAD(input_PAD[2]), .Y(in_y[2]), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__in_c input_pad_3 (.PAD(input_PAD[3]), .Y(in_y[3]), .PU(1'b0), .PD(1'b0));

  (* keep *) gf180mcu_fd_io__asig_5p0 analog_pad_0 (.ASIG5V(analog_PAD[0]));
  (* keep *) gf180mcu_fd_io__asig_5p0 analog_pad_1 (.ASIG5V(analog_PAD[1]));
  (* keep *) gf180mcu_fd_io__asig_5p0 analog_pad_2 (.ASIG5V(analog_PAD[2]));
  (* keep *) gf180mcu_fd_io__asig_5p0 analog_pad_3 (.ASIG5V(analog_PAD[3]));

  (* keep *) gf180mcu_fd_io__dvdd dvdd_pad_0 ();
  (* keep *) gf180mcu_fd_io__dvss dvss_pad_0 ();
  (* keep *) gf180mcu_fd_io__dvdd dvdd_pad_1 ();
  (* keep *) gf180mcu_fd_io__dvss dvss_pad_1 ();
  (* keep *) gf180mcu_fd_io__dvdd dvdd_pad_2 ();
  (* keep *) gf180mcu_fd_io__dvss dvss_pad_2 ();
  (* keep *) gf180mcu_fd_io__dvdd vdd_pad_0 ();
  (* keep *) gf180mcu_fd_io__dvss vss_pad_0 ();

  // Input bidirs 0 to 10, output bidirs 11 to 26, unused bidirs 27 to 37
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_0 (.PAD(bidir_PAD[0]), .Y(bi_y[0]), .A(1'b0), .OE(1'b0), .IE(1'b1), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_1 (.PAD(bidir_PAD[1]), .Y(bi_y[1]), .A(1'b0), .OE(1'b0), .IE(1'b1), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_2 (.PAD(bidir_PAD[2]), .Y(bi_y[2]), .A(1'b0), .OE(1'b0), .IE(1'b1), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_3 (.PAD(bidir_PAD[3]), .Y(bi_y[3]), .A(1'b0), .OE(1'b0), .IE(1'b1), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_4 (.PAD(bidir_PAD[4]), .Y(bi_y[4]), .A(1'b0), .OE(1'b0), .IE(1'b1), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_5 (.PAD(bidir_PAD[5]), .Y(bi_y[5]), .A(1'b0), .OE(1'b0), .IE(1'b1), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_6 (.PAD(bidir_PAD[6]), .Y(bi_y[6]), .A(1'b0), .OE(1'b0), .IE(1'b1), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_7 (.PAD(bidir_PAD[7]), .Y(bi_y[7]), .A(1'b0), .OE(1'b0), .IE(1'b1), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_8 (.PAD(bidir_PAD[8]), .Y(bi_y[8]), .A(1'b0), .OE(1'b0), .IE(1'b1), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_9 (.PAD(bidir_PAD[9]), .Y(bi_y[9]), .A(1'b0), .OE(1'b0), .IE(1'b1), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_10 (.PAD(bidir_PAD[10]), .Y(bi_y[10]), .A(1'b0), .OE(1'b0), .IE(1'b1), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_11 (.PAD(bidir_PAD[11]), .Y(bi_y[11]), .A(dout[0]), .OE(1'b1), .IE(1'b0), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_12 (.PAD(bidir_PAD[12]), .Y(bi_y[12]), .A(dout[1]), .OE(1'b1), .IE(1'b0), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_13 (.PAD(bidir_PAD[13]), .Y(bi_y[13]), .A(dout[2]), .OE(1'b1), .IE(1'b0), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_14 (.PAD(bidir_PAD[14]), .Y(bi_y[14]), .A(dout[3]), .OE(1'b1), .IE(1'b0), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_15 (.PAD(bidir_PAD[15]), .Y(bi_y[15]), .A(dout[4]), .OE(1'b1), .IE(1'b0), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_16 (.PAD(bidir_PAD[16]), .Y(bi_y[16]), .A(dout[5]), .OE(1'b1), .IE(1'b0), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_17 (.PAD(bidir_PAD[17]), .Y(bi_y[17]), .A(dout[6]), .OE(1'b1), .IE(1'b0), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_18 (.PAD(bidir_PAD[18]), .Y(bi_y[18]), .A(dout[7]), .OE(1'b1), .IE(1'b0), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_19 (.PAD(bidir_PAD[19]), .Y(bi_y[19]), .A(count[0]), .OE(1'b1), .IE(1'b0), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_20 (.PAD(bidir_PAD[20]), .Y(bi_y[20]), .A(count[1]), .OE(1'b1), .IE(1'b0), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_21 (.PAD(bidir_PAD[21]), .Y(bi_y[21]), .A(count[2]), .OE(1'b1), .IE(1'b0), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_22 (.PAD(bidir_PAD[22]), .Y(bi_y[22]), .A(count[3]), .OE(1'b1), .IE(1'b0), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_23 (.PAD(bidir_PAD[23]), .Y(bi_y[23]), .A(count[4]), .OE(1'b1), .IE(1'b0), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_24 (.PAD(bidir_PAD[24]), .Y(bi_y[24]), .A(count[5]), .OE(1'b1), .IE(1'b0), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_25 (.PAD(bidir_PAD[25]), .Y(bi_y[25]), .A(count[6]), .OE(1'b1), .IE(1'b0), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_26 (.PAD(bidir_PAD[26]), .Y(bi_y[26]), .A(count[7]), .OE(1'b1), .IE(1'b0), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_27 (.PAD(bidir_PAD[27]), .Y(bi_y[27]), .A(1'b0), .OE(1'b0), .IE(1'b0), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_28 (.PAD(bidir_PAD[28]), .Y(bi_y[28]), .A(1'b0), .OE(1'b0), .IE(1'b0), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_29 (.PAD(bidir_PAD[29]), .Y(bi_y[29]), .A(1'b0), .OE(1'b0), .IE(1'b0), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_30 (.PAD(bidir_PAD[30]), .Y(bi_y[30]), .A(1'b0), .OE(1'b0), .IE(1'b0), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_31 (.PAD(bidir_PAD[31]), .Y(bi_y[31]), .A(1'b0), .OE(1'b0), .IE(1'b0), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_32 (.PAD(bidir_PAD[32]), .Y(bi_y[32]), .A(1'b0), .OE(1'b0), .IE(1'b0), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_33 (.PAD(bidir_PAD[33]), .Y(bi_y[33]), .A(1'b0), .OE(1'b0), .IE(1'b0), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_34 (.PAD(bidir_PAD[34]), .Y(bi_y[34]), .A(1'b0), .OE(1'b0), .IE(1'b0), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_35 (.PAD(bidir_PAD[35]), .Y(bi_y[35]), .A(1'b0), .OE(1'b0), .IE(1'b0), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_36 (.PAD(bidir_PAD[36]), .Y(bi_y[36]), .A(1'b0), .OE(1'b0), .IE(1'b0), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));
  (* keep *) gf180mcu_fd_io__bi_24t bidir_pad_37 (.PAD(bidir_PAD[37]), .Y(bi_y[37]), .A(1'b0), .OE(1'b0), .IE(1'b0), .CS(1'b0), .SL(1'b0), .PU(1'b0), .PD(1'b0));

  assign we = in_y[0];
  assign addr = {bi_y[2:0], in_y[3:1]};
  assign din = bi_y[10:3];
endmodule
