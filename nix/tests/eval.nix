{
  lib,
  runCommand,
  emptyDirectory,
  asix,
  gf180mcu-pdk,
  sky130-pdk,
}:
let
  fab = asix.fabs.wafer-space.gf180mcuD;
  t = asix.mkTapeout {
    ip = emptyDirectory;
    pdk = gf180mcu-pdk;
    inherit fab;
    fabSlot = "0p5x0p5";
  };
  pnr = t.topPnr.buildPhase;
  wrongPdk =
    builtins.tryEval
      (asix.mkTapeout {
        ip = emptyDirectory;
        pdk = sky130-pdk;
        inherit fab;
      }).drvPath;
  skyNoFab = {
    ip = emptyDirectory;
    pdk = sky130-pdk;
  };
  skyNoFabCtl = builtins.tryEval (asix.mkTapeout skyNoFab).drvPath;
  slotWithoutFab =
    builtins.tryEval
      (asix.mkTapeout {
        ip = emptyDirectory;
        pdk = gf180mcu-pdk;
        fabSlot = "1x1";
      }).drvPath;
in
assert lib.assertMsg (lib.hasInfix "__tt_025C_3v30.lib" pnr) "liberty corner not used";
assert lib.assertMsg (lib.hasInfix "techlef/gf180mcu_fd_sc_mcu7t5v0__nom.tlef" pnr)
  "tech LEF path wrong";
assert lib.assertMsg (lib.hasInfix ''DIE_AREA="0 0 1884 2479"'' pnr) "slot minus seal ring wrong";
assert lib.assertMsg (!wrongPdk.success) "fab and PDK mismatch was accepted";
assert lib.assertMsg (!slotWithoutFab.success) "fabSlot without fab was accepted";
assert lib.assertMsg (
  let
    v = asix.mkVerify { tapeout = t; };
    deck = v.nodes."drc-klayout-metal1".buildPhase;
    tableNodes = lib.filterAttrs (n: _: lib.hasPrefix "drc-klayout-" n) v.nodes;
  in
  v.nodes ? "gds-check"
  && !(v.nodes ? "drc-klayout-deck")
  && lib.hasInfix "metal_level=5LM" deck
  && lib.hasInfix "-rd decks=metal1" deck
  && !(lib.hasInfix "/pv/" deck)
  && builtins.length (lib.attrNames tableNodes) == builtins.length gf180mcu-pdk.drcTables
  && lib.all (n: lib.hasInfix "-rd decks=" n.buildPhase) (lib.attrValues tableNodes)
) "mkVerify does not use the PDK passthru";
assert lib.assertMsg (lib.hasInfix "Fab finalize" t.buildPhase) "fab finalize missing with fab";
assert lib.assertMsg (
  t.cells.top.kind == "top"
  && lib.hasSuffix "_final_pwr.v" t.cells.top.netlist
  && t.cells.top.lef == null
) "tapeout cells.top wrong";
assert lib.assertMsg (
  let
    m = asix.mkTapeout {
      ip = emptyDirectory;
      pdk = gf180mcu-pdk;
      macros = [ "Core" ];
    };
  in
  m.cells.Core.kind == "macro"
  && lib.hasSuffix "/Core.gds" m.cells.Core.gds
  && lib.hasSuffix "/Core.lef" m.cells.Core.lef
  && lib.hasInfix "asix-streamout-Core" (
    builtins.unsafeDiscardStringContext m.topStreamout.buildPhase
  )
) "tapeout macro cells wrong";
assert lib.assertMsg (
  let
    nl = asix.mkTapeout {
      ip = emptyDirectory;
      pdk = gf180mcu-pdk.overrideAttrs (o: {
        passthru = o.passthru // {
          ioLib = null;
          sramLib = null;
        };
      });
    };
  in
  !(lib.hasInfix "IO_DIR" nl.topPnr.buildPhase) && !(lib.hasInfix "SRAM_DIR" nl.topPnr.buildPhase)
) "null ioLib or sramLib still exported";
assert lib.assertMsg skyNoFabCtl.success "sky130 without fab was rejected";
assert lib.assertMsg (
  let
    st = asix.mkTapeout skyNoFab;
    v = asix.mkVerify { tapeout = st; };
  in
  !(lib.hasInfix "metal_level" v.nodes."drc-klayout-deck".buildPhase)
  && lib.hasInfix "sky130A_mr.drc" v.nodes."drc-klayout-deck".buildPhase
  && !(lib.hasInfix "Fab finalize" st.buildPhase)
) "sky130 verify or no-fab path wrong";
assert lib.assertMsg (
  let
    v = asix.mkVerify { tapeout = t; };
    vOff = asix.mkVerify {
      tapeout = t;
      xor = false;
    };
  in
  v.nodes ? "streamout-magic-top"
  && v.nodes ? "xor-top"
  && !(vOff.nodes ? "streamout-magic-top")
  && !(vOff.nodes ? "xor-top")
) "xor nodes missing or not gated by xor";
assert lib.assertMsg (
  let
    v = asix.mkVerify {
      tapeout = t;
      drc = [
        "klayout"
        "magic"
      ];
    };
  in
  v.nodes ? "drc-magic" && !((asix.mkVerify { tapeout = t; }).nodes ? "drc-magic")
) "drc-magic node missing or not gated by drc";
assert lib.assertMsg (
  let
    nl = asix.mkTapeout {
      ip = emptyDirectory;
      pdk = gf180mcu-pdk.overrideAttrs (o: {
        passthru = o.passthru // {
          ioLib = null;
          sramLib = null;
        };
      });
    };
    so = (asix.mkVerify { tapeout = nl; }).nodes."streamout-magic-top".buildPhase;
  in
  !(lib.hasInfix "/nonexistent" so)
) "null sramLib or ioLib leaves a nonexistent path in streamout";
assert lib.assertMsg (
  let
    m = asix.mkTapeout {
      ip = emptyDirectory;
      pdk = gf180mcu-pdk;
      macros = [ "m" ];
    };
    v = asix.mkVerify { tapeout = m; };
    off = asix.mkVerify {
      tapeout = m;
      lvs = null;
    };
  in
  v.nodes ? "extract-top"
  && v.nodes ? "extract-m"
  && !(off.nodes ? "extract-top")
  && lib.hasInfix "extract_spice.tcl" v.nodes."extract-top".buildPhase
) "extract nodes missing or not gated by lvs";
assert lib.assertMsg (
  let
    v = asix.mkVerify { tapeout = t; };
    off = asix.mkVerify {
      tapeout = t;
      lvs = null;
    };
  in
  v.nodes ? "lvs-top"
  && !(off.nodes ? "lvs-top")
  && lib.hasInfix "-blackbox -json" v.nodes."lvs-top".buildPhase
) "lvs nodes missing or not gated by lvs";
assert lib.assertMsg (
  let
    v = asix.mkVerify {
      tapeout = t;
      lvs = "klayout";
    };
    skyT = asix.mkTapeout skyNoFab;
    skyNull =
      builtins.tryEval
        (asix.mkVerify {
          tapeout = skyT // {
            pdk = skyT.pdk.overrideAttrs (o: {
              passthru = o.passthru // {
                tech = o.passthru.tech // {
                  klayoutLvs = null;
                };
              };
            });
          };
          lvs = "klayout";
        }).drvPath;
    skyRunner =
      builtins.tryEval
        (asix.mkVerify {
          tapeout = skyT;
          lvs = "klayout";
        }).drvPath;
  in
  v.nodes ? "lvs-klayout-top"
  && !(lib.any (n: lib.hasPrefix "extract-" n || lib.hasPrefix "lvs-top" n) (lib.attrNames v.nodes))
  && lib.hasInfix "gf180mcu.lvs" v.nodes."lvs-klayout-top".buildPhase
  && lib.hasInfix "-rd metal_level=5LM" v.nodes."lvs-klayout-top".buildPhase
  && !skyNull.success
  && !skyRunner.success
) "klayout lvs nodes wrong";
assert lib.assertMsg (
  let
    analogT = t // {
      analogGdsPaths = [ "/analog.gds" ];
    };
    bad = builtins.tryEval (asix.mkVerify { tapeout = analogT; }).drvPath;
    badXor =
      builtins.tryEval
        (asix.mkVerify {
          tapeout = analogT;
          lvs = null;
        }).drvPath;
    ok =
      builtins.tryEval
        (asix.mkVerify {
          tapeout = analogT;
          lvs = "klayout";
          xor = false;
        }).drvPath;
  in
  !bad.success && !badXor.success && ok.success
) "analog GDS with netgen LVS or xor was accepted";
runCommand "asix-eval-tests" { } "touch $out"
