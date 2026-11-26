# Test design for a Tiny Tapeout tile: an 8-bit counter with the standard tile ports.
{ runCommand }:
runCommand "asix-test-ip-tt" { } ''
  mkdir -p $out/rtl
  cp ${./rtl/tt_um_asix_counter.v} $out/rtl/tt_um_asix_counter.v
  cp ${./synth.tcl} $out/synth.tcl
  cp ${./pnr.tcl} $out/pnr.tcl
''
