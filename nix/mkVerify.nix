# mkVerify runs signoff checks on the GDS of a tapeout derivation.
#
# Each check is a node in passthru.nodes. The result collects all nodes and
# fails when a gating node reports FAIL.
#
#   asix.mkVerify {
#     tapeout = myTapeout;
#     drc = [ "klayout" ];
#     gatingDrc = true;
#     antenna = true; # antenna-klayout when the PDK has deck tags
#     density = true; # density-klayout when the PDK has deck tags
#     xor = true;
#     lvs = "netgen"; # or "klayout", or null
#   }
#
# Outputs:
#   $out/result: PASS or FAIL
#   $out/summary: one line per node: name, gating, status
#   $out/<node>: link to each node output
{
  lib,
  callPackage,
  mkCheck,
  collect,
}:
{
  tapeout,
  name ? "asix-verify-${tapeout.topCell or "design"}",
  drc ? [ "klayout" ],
  lvs ? "netgen",
  xor ? true,
  xorIgnoreLayers ? [ ],
  gatingDrc ? true,
  antenna ? true,
  density ? true,
}:
let
  pdk = tapeout.pdk;
  topCell = tapeout.topCell or "top";
  gds = "${tapeout}/${topCell}.gds";
  nodeArgs = {
    inherit
      name
      pdk
      gds
      topCell
      ;
  };

  common = callPackage ./signoff/common.nix { };

  gdsNodes = {
    "gds-check" = callPackage ./signoff/gdsCheck.nix {
      inherit mkCheck common gds;
      name = "${name}-gds-check";
    };
  };
  drcNodes =
    lib.optionalAttrs (lib.elem "klayout" drc) (
      callPackage ./signoff/drcKlayout.nix { inherit mkCheck common; } nodeArgs
    )
    // lib.optionalAttrs (lib.elem "magic" drc) {
      "drc-magic" = callPackage ./signoff/drcMagic.nix { inherit mkCheck; } (
        nodeArgs // { name = "${name}-drc-magic"; }
      );
    };

  # Built when the PDK lists antenna or density deck tags. They gate like DRC.
  adAll = callPackage ./signoff/antennaDensityKlayout.nix { inherit mkCheck common; } nodeArgs;
  antennaNodes = lib.optionalAttrs (lib.elem "klayout" drc) (
    lib.optionalAttrs antenna (lib.filterAttrs (n: _: n == "antenna-klayout") adAll)
    // lib.optionalAttrs density (lib.filterAttrs (n: _: n == "density-klayout") adAll)
  );

  xorNodes = lib.optionalAttrs xor {
    "streamout-magic-top" = callPackage ./signoff/streamoutMagic.nix { inherit mkCheck; } {
      name = "${name}-streamout-magic-top";
      inherit pdk topCell;
      inherit (tapeout) cells;
    };
    "xor-top" = callPackage ./signoff/xor.nix { inherit mkCheck common; } {
      name = "${name}-xor-top";
      inherit topCell;
      gdsA = "${xorNodes."streamout-magic-top"}/top.magic.gds";
      gdsB = tapeout.cells.top.gds;
      ignoreLayers = xorIgnoreLayers;
    };
  };

  extractNodes = lib.optionalAttrs (lvs == "netgen") (
    lib.mapAttrs' (cell: _: {
      name = "extract-${cell}";
      value = callPackage ./signoff/extractMagic.nix { inherit mkCheck; } {
        name = "${name}-extract-${cell}";
        inherit pdk cell;
        inherit (tapeout) cells;
        design = if cell == "top" then topCell else cell;
      };
    }) tapeout.cells
  );

  lvsNodes = lib.optionalAttrs (lvs == "netgen") (
    lib.mapAttrs' (cell: _: {
      name = "lvs-${cell}";
      value = callPackage ./signoff/lvsNetgen.nix { inherit mkCheck; } {
        name = "${name}-lvs-${cell}";
        inherit pdk cell;
        inherit (tapeout) cells;
        design = if cell == "top" then topCell else cell;
        extract = extractNodes."extract-${cell}";
      };
    }) tapeout.cells
  );

  klayoutLvsNodes = lib.optionalAttrs (lvs == "klayout") {
    "lvs-klayout-top" = callPackage ./signoff/lvsKlayout.nix { inherit mkCheck; } {
      name = "${name}-lvs-klayout-top";
      inherit pdk topCell gds;
      inherit (tapeout) cells;
    };
  };

  nodes =
    gdsNodes // drcNodes // antennaNodes // xorNodes // extractNodes // lvsNodes // klayoutLvsNodes;
  gating =
    lib.attrNames gdsNodes
    ++ lib.optionals gatingDrc (lib.attrNames drcNodes ++ lib.attrNames antennaNodes)
    ++ lib.attrNames xorNodes
    ++ lib.attrNames extractNodes
    ++ lib.attrNames lvsNodes
    ++ lib.attrNames klayoutLvsNodes;
in
assert lib.assertMsg (lib.all (
  d:
  lib.elem d [
    "klayout"
    "magic"
  ]
) drc) "mkVerify: drc takes klayout and magic";
assert lib.assertMsg
  (
    lib.elem "klayout" drc
    || !(
      (antenna && (pdk.klayoutAntennaDecks or [ ]) != [ ])
      || (density && (pdk.klayoutDensityDecks or [ ]) != [ ])
    )
  )
  "mkVerify: antenna and density run from the KLayout deck. Add klayout to drc, or set antenna = false and density = false.";
assert lib.assertMsg ((tapeout.analogGdsPaths or [ ]) == [ ] || (lvs != "netgen" && !xor))
  "mkVerify: netgen LVS and xor read the GDS before the analog merge. Use lvs = \"klayout\" or null, and xor = false, with analog GDS.";
assert lib.assertMsg (lib.elem lvs [
  null
  "netgen"
  "klayout"
]) "mkVerify: lvs takes netgen, klayout or null";
(collect { inherit name nodes gating; }).overrideAttrs (old: {
  passthru = (old.passthru or { }) // {
    inherit
      tapeout
      pdk
      topCell
      nodes
      gating
      ;
  };
})
