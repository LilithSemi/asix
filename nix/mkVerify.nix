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
#     fabPrecheck = true; # fab-precheck, and fab-precheck-tool when the fab has a precheck program
#     padPowerLink = true; # pad-power-link when the PDK lists power pad cells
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
  fabPrecheck ? true,
  fabPrecheckTool ? true,
  padPowerLink ? true,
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

  drcLayerMap = if fab == null then [ ] else fab.drcLayerMap or [ ];
  drcGds =
    if drcLayerMap == [ ] then
      gds
    else
      "${
        callPackage ./signoff/drcLayerMap.nix { inherit common; } {
          name = "${name}-drc-gds";
          inherit gds topCell;
          layerMap = drcLayerMap;
        }
      }/${topCell}.gds";
  drcArgs = nodeArgs // {
    gds = drcGds;
  };

  gdsNodes = {
    "gds-check" = callPackage ./signoff/gdsCheck.nix {
      inherit mkCheck common gds;
      name = "${name}-gds-check";
    };
    "pnr-reports" = callPackage ./signoff/pnrReports.nix { inherit mkCheck; } {
      name = "${name}-pnr-reports";
      pnrDirs =
        lib.optional (tapeout ? topPnr) tapeout.topPnr ++ lib.attrValues (tapeout.macroDerivations or { });
    };
  };
  drcNodes =
    lib.optionalAttrs (lib.elem "klayout" drc) (
      callPackage ./signoff/drcKlayout.nix { inherit mkCheck common; } (
        drcArgs // { exclude = klayoutDrcExclude; }
      )
    )
    // lib.optionalAttrs (lib.elem "magic" drc) {
      "drc-magic" = callPackage ./signoff/drcMagic.nix { inherit mkCheck; } (
        drcArgs
        // {
          name = "${name}-drc-magic";
          flatglob = if fab == null then [ ] else fab.magicGdsFlatglob or [ ];
        }
      );
    };

  # Built when the PDK lists antenna or density deck tags. They gate like DRC.
  adAll = callPackage ./signoff/antennaDensityKlayout.nix { inherit mkCheck common; } drcArgs;
  # The fab list can name the antenna and density decks too. A fab that adds fill after its
  # precheck excludes density.
  antennaNodes = lib.optionalAttrs (lib.elem "klayout" drc) (
    lib.optionalAttrs (antenna && !lib.elem "antenna" klayoutDrcExclude) (
      lib.filterAttrs (n: _: n == "antenna-klayout") adAll
    )
    // lib.optionalAttrs (density && !lib.elem "density" klayoutDrcExclude) (
      lib.filterAttrs (n: _: n == "density-klayout") adAll
    )
  );

  fab = tapeout.fab or null;
  fabKind = if fab == null then null else fab.kind or "die";
  isBlock = fabKind == "block";
  klayoutDrcExclude = fab.klayoutDrcExclude or [ ];
  fabNodes = lib.optionalAttrs (fabPrecheck && fab != null) {
    "fab-precheck" = callPackage ./signoff/fabPrecheck.nix { inherit mkCheck common; } (
      {
        name = "${name}-fab-precheck";
        inherit
          fab
          gds
          topCell
          lvs
          ;
      }
      // (
        if isBlock then
          {
            block = fab.blocks.${tapeout.fabBlock} // tapeout.blockRules;
            inherit (tapeout) layerMap;
          }
        else
          {
            dieWidthUm = fab.slots.${tapeout.fabSlot}.w;
            dieHeightUm = fab.slots.${tapeout.fabSlot}.h;
          }
      )
    );
  };

  hasTool = fabPrecheckTool && fab != null && fab ? precheck;
  ttRunner = hasTool && (fab.precheck.runner or "librelane") == "tt";
  toolErrors = import ./signoff/toolGuards.nix {
    inherit fab isBlock hasTool;
    fabSlot = tapeout.fabSlot or null;
  };
  fabToolNodes = lib.optionalAttrs hasTool {
    "fab-precheck-tool" =
      if ttRunner then
        callPackage ./signoff/fabPrecheckTt.nix { inherit mkCheck; } {
          name = "${name}-fab-precheck-tool";
          inherit pdk gds topCell;
          inherit (fab) precheck;
          lef = tapeout.topLef;
          netlist = tapeout.cells.top.netlist;
          tiles = tapeout.fabBlock;
        }
      else
        callPackage ./signoff/fabPrecheckTool.nix { inherit mkCheck; } {
          name = "${name}-fab-precheck-tool";
          inherit pdk gds topCell;
          inherit (fab) precheck;
          slot = tapeout.fabSlot;
        };
  };

  padLinkNodes = lib.optionalAttrs (padPowerLink && (pdk.ioPowerCells or null) != null) {
    "pad-power-link" = callPackage ./signoff/padPowerLink.nix { inherit mkCheck common; } {
      name = "${name}-pad-power-link";
      inherit pdk gds topCell;
      inherit (tapeout.cells.top) def netlist;
    };
  };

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
    gdsNodes
    // fabNodes
    // fabToolNodes
    // padLinkNodes
    // drcNodes
    // antennaNodes
    // xorNodes
    // extractNodes
    // lvsNodes
    // klayoutLvsNodes;
  gating =
    lib.attrNames gdsNodes
    ++ lib.attrNames fabNodes
    ++ lib.attrNames fabToolNodes
    ++ lib.attrNames padLinkNodes
    ++ lib.optionals gatingDrc (lib.attrNames drcNodes ++ lib.attrNames antennaNodes)
    ++ lib.attrNames xorNodes
    ++ lib.attrNames extractNodes
    ++ lib.attrNames lvsNodes
    ++ lib.attrNames klayoutLvsNodes;
in
assert lib.assertMsg
  (!(fabPrecheck && fab != null && !isBlock) || (tapeout.fabSlot or null) != null)
  "mkVerify: fab-precheck needs the die size of the fab slot. Set fabSlot on the tapeout, or fabPrecheck = false.";
assert lib.assertMsg (!(fabPrecheck && isBlock) || (tapeout.fabBlock or null) != null)
  "mkVerify: fab-precheck needs the block size. Set fabBlock on the tapeout, or fabPrecheck = false.";
assert lib.assertMsg (toolErrors == [ ]) (lib.head toolErrors);
assert lib.assertMsg
  (lib.all (
    t:
    lib.elem t (
      (pdk.drcTables or [ ])
      ++ [
        "antenna"
        "density"
      ]
    )
  ) klayoutDrcExclude)
  "mkVerify: klayoutDrcExclude of the fab names a tag that is not in pdk.drcTables, antenna or density";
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
