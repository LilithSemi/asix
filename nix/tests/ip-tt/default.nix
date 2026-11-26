# Test design for a Tiny Tapeout tile: an 8-bit counter with the standard tile ports.
# cells.tcl holds the cells and the values of the PDK that the scripts use.
{
  lib,
  runCommand,
  pdk,
}:
let
  c = pdk.stdCells;
  list = l: "{${lib.concatStringsSep " " l}}";
  cellsTcl = builtins.toFile "cells.tcl" ''
    set tie_hi_cell ${c.tieHi.cell}
    set tie_hi_pin ${c.tieHi.pin}
    set tie_lo_cell ${c.tieLo.cell}
    set tie_lo_pin ${c.tieLo.pin}
    set buffer_cell ${c.buffer.cell}
    set buffer_in ${c.buffer.input}
    set buffer_out ${c.buffer.output}
    set tap_cell ${c.tap}
    set tap_distance ${toString c.tapDistanceUm}
    set endcap_cell ${c.endcap}
    set clock_root ${c.clockRoot}
    set clock_buffers ${list c.clockBuffers}
    set diode_cell ${c.diode}
    set fill_cells ${list c.fill}
    set dont_use ${list c.dontUse}
    set power_pins ${list c.powerPins}
    set ground_pins ${list c.groundPins}
    set rail_layer ${c.railLayer}
    set rail_width ${toString c.railWidthUm}
    set route_min_layer ${c.routeMinLayer}
  '';
in
runCommand "asix-test-ip-tt-${pdk.variant}" { } ''
  mkdir -p $out/rtl
  cp ${./rtl/tt_um_asix_counter.v} $out/rtl/tt_um_asix_counter.v
  cp ${./synth.tcl} $out/synth.tcl
  cp ${./pnr.tcl} $out/pnr.tcl
  cp ${cellsTcl} $out/cells.tcl
''
