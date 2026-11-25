# Test design with a gf180mcu_fd_io pad ring for the 0p5x0p5 wafer.space slot.
# The core is the counter and SRAM of ../ip.
{ runCommand }:
runCommand "asix-test-ip-wafer-space" { } ''
  mkdir -p $out/rtl
  cp ${../ip/rtl/lvs_demo.v} $out/rtl/lvs_demo.v
  cp ${./rtl/chip_top.v} $out/rtl/chip_top.v
  cp ${./synth.tcl} $out/synth.tcl
  cp ${./pnr.tcl} $out/pnr.tcl
''
