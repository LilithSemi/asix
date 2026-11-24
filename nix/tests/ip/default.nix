# Small test design: an 8-bit counter and, unless sram is false, one SRAM macro.
# It plays the role of the Harbor generator in tests.
{
  runCommand,
  sram ? true,
}:
runCommand "asix-test-ip" { } ''
  mkdir -p $out/rtl
  cp ${./rtl/lvs_demo.v} $out/rtl/lvs_demo.v
  cp ${./synth.tcl} $out/synth.tcl
  cp ${./pnr.tcl} $out/pnr.tcl
  echo "set with_sram ${if sram then "1" else "0"}" > $out/config.tcl
''
