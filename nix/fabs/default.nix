# Fab data per fab and PDK variant. Optional field lvs = { required; tools; } names the LVS
# that the fab requires and the mkVerify lvs values it accepts. A fab without lvs needs no LVS.
{ callPackage }:
{
  wafer-space = callPackage ./wafer-space.nix { };
}
