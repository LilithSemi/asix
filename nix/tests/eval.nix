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
  in
  lib.hasInfix "metal_level=5LM" v.buildPhase
  && lib.hasInfix "--variant=D" v.buildPhase
  && !(lib.hasInfix "/pv/" v.buildPhase)
) "mkVerify does not use the PDK passthru";
assert lib.assertMsg (lib.hasInfix "Fab finalize" t.buildPhase) "fab finalize missing with fab";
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
  !(lib.hasInfix "--variant" v.buildPhase)
  && !(lib.hasInfix "metal_level" v.buildPhase)
  && lib.hasInfix "sky130A_mr.drc" v.buildPhase
  && !(lib.hasInfix "Fab finalize" st.buildPhase)
) "sky130 verify or no-fab path wrong";
runCommand "asix-eval-tests" { } "touch $out"
