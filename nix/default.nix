# asix build infrastructure.
#
# Provides composable builder functions for ASIC tapeout and verification:
#
#   asix.mkTapeout: ASIC tapeout flow (Yosys + OpenROAD + KLayout)
#   asix.streamoutKlayout: KLayout DEF to GDS for one cell
#   asix.mkVerify: GDS physical verification (DRC/LVS)
#   asix.mkCheck: signoff check node builder
#   asix.collect: joins check nodes into one result
#   asix.fabs: fab shuttle rules, keyed by fab and PDK variant
#
# Example usage in a downstream flake:
#
#   {
#     inputs.asix.url = "github:MidstallSoftware/asix";
#     outputs = { self, nixpkgs, asix, ... }:
#       let
#         pkgs = import nixpkgs {
#           system = "x86_64-linux";
#           overlays = [ asix.overlays.default ];
#         };
#       in {
#         packages.x86_64-linux = {
#           my-tapeout = pkgs.asix.mkTapeout {
#             ip = myIp;
#             topCell = "MySoC";
#             pdk = pkgs.gf180mcu-pdk;
#             fab = pkgs.asix.fabs.wafer-space.gf180mcuD;
#             fabSlot = "0p5x0p5";
#             clockPeriodNs = 20;
#           };
#
#           my-verify = pkgs.asix.mkVerify {
#             tapeout = self.packages.x86_64-linux.my-tapeout;
#           };
#         };
#       };
#   }
{ lib, callPackage }:
let
  streamoutKlayout = callPackage ./streamoutKlayout.nix { };
  mkCheck = callPackage ./signoff/mkCheck.nix { };
  collect = callPackage ./signoff/collect.nix { };
in
{
  inherit streamoutKlayout mkCheck collect;
  mkTapeout = callPackage ./mkTapeout.nix { inherit streamoutKlayout; };
  mkVerify = callPackage ./mkVerify.nix { inherit mkCheck collect; };
  checkPdk = callPackage ./checkPdk.nix { };
  fabs = callPackage ./fabs { };
}
