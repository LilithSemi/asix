# Fab data per fab and PDK variant. Optional field lvs = { required; tools; } names the LVS
# that the fab requires and the mkVerify lvs values it accepts. A fab without lvs needs no LVS.
#
# Field kind is "die" or "block". A fab without kind is a "die" fab. A die fab takes a whole
# die, and the design picks a slot from the slots field. A block fab owns the chip, and the design
# is one block from the blocks field, as { w; h; def; }. w and h are in um and def is the DEF
# template with the die area and the pin positions. A block fab also sets boundaryLayer,
# powerPins = { layer; minWidthUm; power; ground; }, forbiddenLayers, topCellPattern and precheck.
# precheck = { src; runner; } names the precheck program of the fab. The runner "tt" runs the
# Tiny Tapeout precheck. Without a runner, the program is the LibreLane based precheck.
# A block entry can set its own powerPins and forbiddenLayers.
{ callPackage }:
{
  wafer-space = callPackage ./wafer-space.nix { };
  tiny-tapeout = callPackage ./tiny-tapeout.nix { };
}
