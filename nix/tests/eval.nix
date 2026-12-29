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
  lvsOf =
    lvs: fabData:
    import ../signoff/fabLvsLine.nix {
      fab = fabData;
      inherit lvs;
    };
  lvsFab = fab // {
    lvs = {
      required = true;
      tools = [ "netgen" ];
    };
  };
  die = {
    dieWidthUm = 1400;
    dieHeightUm = 1400;
  };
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
  tt = asix.fabs.tiny-tapeout.gf180mcuD;
  ttArgs = {
    ip = emptyDirectory;
    pdk = gf180mcu-pdk;
    fab = tt;
    fabBlock = "1x1";
    topCell = "tt_um_eval";
  };
  ttTapeout = asix.mkTapeout ttArgs;
  accepted = args: (builtins.tryEval (asix.mkTapeout args).drvPath).success;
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
assert lib.assertMsg (lib.hasInfix ''DIE_AREA="26 26 1910 2505"'' pnr)
  "slot minus seal ring margin wrong";
assert lib.assertMsg (
  let
    rc = builtins.readFile t.rcTcl;
    skyT = asix.mkTapeout skyNoFab;
  in
  lib.hasInfix "set_layer_rc -layer Metal2 -resistance 2.25636E-01 -capacitance 1.35357E-04\n" rc
  && lib.hasInfix "set_layer_rc -via Via1 -resistance 4.5\n" rc
  && lib.hasInfix ''set_wire_rc -signal -layers "Metal2 Metal3 Metal4"'' rc
  && lib.hasInfix ''set_wire_rc -clock -layers "Metal2 Metal3 Metal4"'' rc
  && !lib.hasInfix "read_" rc
  && lib.hasInfix (builtins.unsafeDiscardStringContext "export RC_TCL=\"${t.rcTcl}\"") (
    builtins.unsafeDiscardStringContext pnr
  )
  &&
    builtins.readFile skyT.rcTcl == "set_wire_rc -signal -layer met2\nset_wire_rc -clock -layer met5\n"
  && lib.hasInfix "export RC_TCL=" skyT.topPnr.buildPhase
) "rc.tcl text or RC_TCL export wrong";
assert lib.assertMsg (!wrongPdk.success) "fab and PDK mismatch was accepted";
assert lib.assertMsg (!slotWithoutFab.success) "fabSlot without fab was accepted";
assert lib.assertMsg (
  let
    v = asix.mkVerify { tapeout = t; };
    deck = v.nodes."drc-klayout-metal1".buildPhase;
    extraNames = map (n: "drc-klayout-${n}") (lib.attrNames gf180mcu-pdk.klayoutExtraDrc);
    tableNodes = lib.filterAttrs (
      n: _: lib.hasPrefix "drc-klayout-" n && !(lib.elem n extraNames)
    ) v.nodes;
    skyV = asix.mkVerify { tapeout = asix.mkTapeout skyNoFab; };
  in
  v.nodes ? "gds-check"
  && v.nodes ? "drc-klayout-dummy-metal"
  && lib.elem "drc-klayout-dummy-metal" v.gating
  && lib.hasInfix "gf180mcu_dummy_metal.drc" v.nodes."drc-klayout-dummy-metal".buildPhase
  && !(lib.any (lib.hasInfix "dummy-metal") (lib.attrNames skyV.nodes))
  && !(v.nodes ? "drc-klayout-deck")
  && lib.hasInfix "metal_level=5LM" deck
  && lib.hasInfix "-rd decks=metal1" deck
  && !(lib.hasInfix "/pv/" deck)
  &&
    builtins.length (lib.attrNames tableNodes)
    == builtins.length (lib.subtractLists fab.klayoutDrcExclude gf180mcu-pdk.drcTables)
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
      inherit (die) dieWidthUm dieHeightUm;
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
      inherit (die) dieWidthUm dieHeightUm;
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
      antenna = false;
      density = false;
    };
    sky = asix.mkVerify { tapeout = asix.mkTapeout skyNoFab; };
  in
  lib.hasInfix "-rd decks=antenna" v.nodes."antenna-klayout".buildPhase
  && lib.hasInfix "-rd decks=density" v.nodes."density-klayout".buildPhase
  && !(vOff.nodes ? "antenna-klayout")
  && !(vOff.nodes ? "density-klayout")
  && !(sky.nodes ? "antenna-klayout")
  && !(sky.nodes ? "density-klayout")
  && lib.elem "antenna-klayout" v.gating
  && lib.elem "density-klayout" v.gating
  && !(builtins.tryEval
    (asix.mkVerify {
      tapeout = t;
      drc = [ "magic" ];
    }).name
  ).success
) "antenna and density nodes wrong";
assert lib.assertMsg (
  let
    st = asix.mkTapeout skyNoFab;
    noFill = asix.mkTapeout {
      ip = emptyDirectory;
      inherit (die) dieWidthUm dieHeightUm;
      pdk = gf180mcu-pdk;
      fill = false;
    };
  in
  lib.hasInfix "=== Fill ===" t.buildPhase
  && lib.hasInfix "fill_all.rb" t.buildPhase
  && lib.hasInfix "prune_top_cells.py" t.buildPhase
  && !(lib.hasInfix "=== Fill ===" noFill.buildPhase)
  && !(lib.hasInfix "=== Fill ===" st.buildPhase)
) "fill step wrong";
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
      inherit (die) dieWidthUm dieHeightUm;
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
      inherit (die) dieWidthUm dieHeightUm;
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
assert lib.assertMsg (
  let
    analogT = asix.mkTapeout {
      ip = emptyDirectory;
      inherit (die) dieWidthUm dieHeightUm;
      pdk = gf180mcu-pdk;
      analogGdsPaths = [ "/analog.gds" ];
    };
    idx = s: builtins.stringLength (builtins.head (lib.splitString s analogT.buildPhase));
  in
  idx "=== Merge analog GDS ===" < idx "=== Fill ==="
) "fill runs before the analog merge";
assert lib.assertMsg (
  let
    optT = asix.mkTapeout {
      ip = emptyDirectory;
      inherit (die) dieWidthUm dieHeightUm;
      pdk = gf180mcu-pdk.overrideAttrs (o: {
        passthru = o.passthru // {
          klayoutFillerOptions = {
            Keep = true;
            Text = "yes";
            Off = false;
            OffString = "false";
          };
        };
      });
    };
  in
  lib.hasInfix "-rd Keep=true" optT.buildPhase
  && lib.hasInfix "-rd Text=yes" optT.buildPhase
  && !(lib.hasInfix "-rd Off" optT.buildPhase)
) "false filler options reach the fill script";
assert lib.assertMsg (lib.hasInfix "-rd Metal2_ignore_active=true" t.buildPhase)
  "the filler options of the fab do not reach the fill script";
assert lib.assertMsg (
  let
    v = asix.mkVerify { tapeout = t; };
  in
  lib.hasInfix "-drc-gds/" v.nodes."drc-klayout-metal2".buildPhase
  && !(lib.hasInfix "-drc-gds/" v.nodes."xor-top".buildPhase)
) "the DRC nodes do not read the GDS with the layer map of the fab";
assert lib.assertMsg (
  let
    v = asix.mkVerify {
      tapeout = t;
      lvs = "klayout";
    };
  in
  lib.hasInfix "\"gf180mcu_fd_sc_mcu7t5v0__antenna\"" v.nodes."lvs-klayout-top".buildPhase
  && gf180mcu-pdk.antennaCell == "gf180mcu_fd_sc_mcu7t5v0__antenna"
  && sky130-pdk.antennaCell == null
) "klayout lvs does not take the antenna cell from the PDK";
assert lib.assertMsg (
  let
    ring =
      args:
      asix.mkTapeout (
        {
          ip = emptyDirectory;
          pdk = gf180mcu-pdk;
        }
        // args
      );
    r = ring die;
    analogR = ring (
      die
      // {
        inherit fab;
        analogGdsPaths = [ "/analog.gds" ];
      }
    );
    marginOff =
      builtins.tryEval
        (ring (
          die
          // {
            sealRing = false;
            coreMarginUm = 30;
          }
        )).drvPath;
    idx = s: builtins.stringLength (builtins.head (lib.splitString s analogR.buildPhase));
    off = ring (die // { sealRing = false; });
    wide = ring (die // { coreMarginUm = 30; });
    tooNarrow = builtins.tryEval (ring (die // { coreMarginUm = 20; })).drvPath;
    noDie = builtins.tryEval (ring { }).drvPath;
    tinyDie =
      builtins.tryEval
        (ring {
          dieWidthUm = 40;
          dieHeightUm = 40;
        }).drvPath;
    sky = asix.mkTapeout (
      {
        ip = emptyDirectory;
        pdk = sky130-pdk;
      }
      // die
    );
  in
  lib.hasInfix "=== Seal ring ===" r.buildPhase
  && lib.hasInfix "seal_ring.py" r.buildPhase
  && lib.hasInfix ''DIE_AREA="26 26 1374 1374"'' r.topPnr.buildPhase
  && idx "=== Seal ring ===" < idx "=== Stamp Nix store path ==="
  && idx "=== Stamp Nix store path ===" < idx "=== Fab finalize ==="
  && idx "=== Fab finalize ===" < idx "=== Merge analog GDS ==="
  && idx "=== Merge analog GDS ===" < idx "=== Fill ==="
  && idx "=== Fill ===" < idx "=== Prune empty fill cells ==="
  && !marginOff.success
  && !(lib.hasInfix "=== Seal ring ===" off.buildPhase)
  && lib.hasInfix ''DIE_AREA="0 0 1400 1400"'' off.topPnr.buildPhase
  && lib.hasInfix ''DIE_AREA="30 30 1370 1370"'' wide.topPnr.buildPhase
  && lib.hasInfix "=== Seal ring ===" t.buildPhase
  && !(lib.hasInfix "=== Seal ring ===" sky.buildPhase)
  && !tooNarrow.success
  && !noDie.success
  && !tinyDie.success
) "seal ring step wrong";
assert lib.assertMsg (
  let
    v = asix.mkVerify { tapeout = t; };
    off = asix.mkVerify {
      tapeout = t;
      fabPrecheck = false;
    };
    toolOff = asix.mkVerify {
      tapeout = t;
      fabPrecheckTool = false;
    };
    sky = asix.mkVerify { tapeout = asix.mkTapeout skyNoFab; };
    gfNoFab = asix.mkVerify {
      tapeout = asix.mkTapeout (
        {
          ip = emptyDirectory;
          pdk = gf180mcu-pdk;
        }
        // die
      );
    };
    badExclude =
      builtins.tryEval
        (asix.mkVerify {
          tapeout = asix.mkTapeout {
            ip = emptyDirectory;
            pdk = gf180mcu-pdk;
            fab = fab // {
              klayoutDrcExclude = [ "cupp" ];
            };
            fabSlot = "0p5x0p5";
          };
        }).drvPath;
    dieMismatch =
      builtins.tryEval
        (asix.mkTapeout {
          ip = emptyDirectory;
          pdk = gf180mcu-pdk;
          inherit fab;
          fabSlot = "0p5x0p5";
          dieWidthUm = 1000;
        }).drvPath;
    slotNeeded =
      builtins.tryEval
        (asix.mkVerify {
          tapeout = asix.mkTapeout (
            {
              ip = emptyDirectory;
              pdk = gf180mcu-pdk;
              inherit fab;
            }
            // die
          );
        }).drvPath;
    names = map (c: c.name) fab.idCells;
  in
  !(fab ? sealRing)
  &&
    fab.sealRingLayer == {
      layer = 167;
      datatype = 5;
    }
  &&
    names == [
      "gf180mcu_ws_ip__qrcode_id"
      "gf180mcu_ws_ip__shuttle_id"
      "gf180mcu_ws_ip__project_id"
      "gf180mcu_ws_ip__marker"
    ]
  && lib.all (n: lib.hasInfix n t.buildPhase) names
  && t.effectiveDieWidthUm == 1936
  && t.effectiveDieHeightUm == 2531
  && v.nodes ? "fab-precheck"
  && lib.elem "fab-precheck" v.gating
  && !(v.nodes ? "drc-klayout-cup")
  && gfNoFab.nodes ? "drc-klayout-cup"
  && lib.elem "drc-klayout-cup" gfNoFab.gating
  && !badExclude.success
  && lib.elem "drc-klayout-metal1" v.gating
  && v.nodes ? "pad-power-link"
  && lib.elem "pad-power-link" v.gating
  && !(sky.nodes ? "pad-power-link")
  && v.nodes ? "fab-precheck-tool"
  && lib.elem "fab-precheck-tool" v.gating
  && !(toolOff.nodes ? "fab-precheck-tool")
  && toolOff.nodes ? "fab-precheck"
  && !(off.nodes ? "fab-precheck")
  && lib.hasInfix ''case " gf180mcu_fd_io " in'' v.nodes."extract-top".buildPhase
  && !lib.hasInfix ''case " sky130_fd_io " in'' sky.nodes."extract-top".buildPhase
  && !dieMismatch.success
  && !slotNeeded.success
  && !(sky.nodes ? "fab-precheck")
) "fab data, ID cells or fab-precheck node wrong";
assert lib.assertMsg (
  lvsOf "netgen" lvsFab == {
    ok = true;
    line = "LVS with netgen as required by wafer-space";
  }
  &&
    lvsOf null lvsFab == {
      ok = false;
      line = "wafer-space requires LVS with netgen, mkVerify lvs is off";
    }
  &&
    lvsOf "klayout" lvsFab == {
      ok = false;
      line = "wafer-space requires LVS with netgen, mkVerify lvs is klayout";
    }
  &&
    lvsOf null fab == {
      ok = true;
      line = "LVS not required by wafer-space, mkVerify lvs is off";
    }
  && (asix.mkVerify {
    tapeout = t;
    lvs = null;
  }).nodes
    ? "fab-precheck"
) "fab LVS rule wrong";
assert lib.assertMsg (
  let
    pnr = builtins.unsafeDiscardStringContext ttTapeout.topPnr.buildPhase;
    build = builtins.unsafeDiscardStringContext ttTapeout.buildPhase;
    big = asix.mkTapeout (ttArgs // { fabBlock = "4x8"; });
  in
  lib.hasInfix ''DIE_AREA="0 0 346.640000 160.720000"'' pnr
  && lib.hasInfix (builtins.unsafeDiscardStringContext ''export DEF_TEMPLATE="${tt.blocks."1x1".def}"'') pnr
  && lib.hasInfix "=== Block boundary ===" build
  && lib.hasInfix "block_boundary.py" build
  && !(lib.hasInfix "=== Stamp" build)
  && !(lib.hasInfix "=== Seal ring ===" build)
  && !(lib.hasInfix "=== Fab finalize ===" build)
  && !(lib.hasInfix "=== Fill ===" build)
  && lib.hasInfix ''DIE_AREA="0 0 1440.320000 1560.160000"'' (
    builtins.unsafeDiscardStringContext big.topPnr.buildPhase
  )
  && ttTapeout.effectiveDieWidthUm == 346.64
  && !(lib.hasInfix "DEF_TEMPLATE" (builtins.unsafeDiscardStringContext t.topPnr.buildPhase))
  && lib.hasInfix "=== Stamp" (builtins.unsafeDiscardStringContext t.buildPhase)
) "block fab tapeout wrong";
assert lib.assertMsg (accepted ttArgs) "block fab tapeout was rejected";
assert lib.assertMsg (
  !accepted {
    ip = emptyDirectory;
    pdk = gf180mcu-pdk;
    inherit fab;
    fabBlock = "1x1";
  }
) "fabBlock with a die fab was accepted";
assert lib.assertMsg (
  !accepted {
    ip = emptyDirectory;
    pdk = gf180mcu-pdk;
    fabBlock = "1x1";
  }
) "fabBlock without fab was accepted";
assert lib.assertMsg (
  !accepted (ttArgs // { fabSlot = "1x1"; })
) "fabSlot with a block fab was accepted";
assert lib.assertMsg (
  !accepted (builtins.removeAttrs ttArgs [ "fabBlock" ])
) "block fab without fabBlock was accepted";
assert lib.assertMsg (!accepted (ttArgs // { fabBlock = "9x9"; })) "unknown block was accepted";
assert lib.assertMsg (
  !accepted (ttArgs // { topCell = "my_top"; })
) "top cell name outside topCellPattern was accepted";
assert lib.assertMsg (
  !accepted (ttArgs // { dieWidthUm = 400; })
) "dieWidthUm that differs from the block was accepted";
assert lib.assertMsg (
  !accepted (ttArgs // { coreMarginUm = 26; })
) "coreMarginUm with a block fab was accepted";
assert lib.assertMsg (
  !accepted (ttArgs // { fab = removeAttrs tt [ "topCellPattern" ]; })
) "block fab without topCellPattern was accepted";
assert lib.assertMsg (
  let
    micro = (asix.mkTapeout (ttArgs // { fabBlock = "micro"; })).blockRules;
    one = ttTapeout.blockRules;
  in
  micro.powerPins.layer == "Metal3"
  && one.powerPins.layer == "Metal4"
  && one.powerPins.power == "VPWR"
  && one.powerPins.ground == "VGND"
  && micro.forbiddenLayers != one.forbiddenLayers
  && lib.hasInfix ''export POWER_PIN_LAYER="Metal3"'' (
    builtins.unsafeDiscardStringContext
      (asix.mkTapeout (ttArgs // { fabBlock = "micro"; })).topPnr.buildPhase
  )
) "micro block rules wrong";
assert lib.assertMsg (
  let
    v = asix.mkVerify {
      tapeout = ttTapeout;
      fabPrecheckTool = false;
    };
    micro = asix.mkVerify {
      tapeout = asix.mkTapeout (ttArgs // { fabBlock = "micro"; });
      fabPrecheckTool = false;
    };
    node = v.nodes."fab-precheck".buildPhase;
  in
  lib.hasInfix ''DIE_W_UM="${toString tt.blocks."1x1".w}"'' node
  && lib.hasInfix ''DIE_H_UM="${toString tt.blocks."1x1".h}"'' node
  && lib.hasInfix "TEMPLATE_DEF=" node
  && lib.hasInfix ''DIE_W_UM="${toString tt.blocks.micro.w}"'' micro.nodes."fab-precheck".buildPhase
  && !(v.nodes ? "fab-precheck-tool")
  && v.nodes ? "antenna-klayout"
  && !(v.nodes ? "density-klayout")
) "block fab fab-precheck node wrong";
assert lib.assertMsg (
  let
    sky = asix.fabs.tiny-tapeout.sky130A;
    skyArgs = {
      ip = emptyDirectory;
      pdk = sky130-pdk;
      fab = sky;
      fabBlock = "1x1";
      topCell = "tt_um_eval";
    };
    skyTapeout = asix.mkTapeout skyArgs;
    skyMicro = asix.mkTapeout (skyArgs // { fabBlock = "micro"; });
    skyVerify = asix.mkVerify { tapeout = skyTapeout; };
    pnr = builtins.unsafeDiscardStringContext skyTapeout.topPnr.buildPhase;
  in
  lib.hasInfix ''DIE_AREA="0 0 161.000000 111.520000"'' pnr
  && lib.hasInfix ''export POWER_PIN_LAYER="met4"'' pnr
  && skyTapeout.blockRules.powerPins.minWidthUm == 1.2
  && skyMicro.blockRules.powerPins.layer == "met3"
  && skyTapeout.layerMap == "${sky130-pdk}/${sky130-pdk.pdkPath}/${sky130-pdk.tech.klayoutDefMap}"
  && skyVerify.nodes ? "fab-precheck-tool"
  && skyVerify.nodes ? "drc-klayout-deck"
  && !accepted (skyArgs // { pdk = gf180mcu-pdk; })
  && !accepted (ttArgs // { fab = sky; })
) "sky130A block fab tapeout wrong";
assert lib.assertMsg (
  let
    v = asix.mkVerify { tapeout = ttTapeout; };
    node = v.nodes."fab-precheck-tool".buildPhase;
  in
  (builtins.tryEval v.drvPath).success
  && lib.elem "fab-precheck-tool" v.gating
  && lib.hasInfix "precheck.py" node
  && lib.hasInfix "--tech ${gf180mcu-pdk.variant}" node
  && lib.hasInfix "tiles: 1x1" node
  && lib.hasInfix (builtins.unsafeDiscardStringContext ttTapeout.topLef) node
) "fab precheck program with a block fab wrong";
assert lib.assertMsg (
  let
    guards = import ../signoff/toolGuards.nix;
    dieFab = asix.fabs.wafer-space.gf180mcuD;
    withRunner =
      f: runner:
      f
      // {
        precheck = f.precheck // {
          inherit runner;
        };
      };
    verifyOf = tapeout: args: builtins.tryEval (asix.mkVerify ({ inherit tapeout; } // args)).drvPath;
    dieTapeout = asix.mkTapeout {
      ip = emptyDirectory;
      pdk = gf180mcu-pdk;
      fab = withRunner dieFab "TT";
      fabSlot = "0p5x0p5";
    };
    slotMsg = "mkVerify: the fab precheck program needs the slot. Set fabSlot on the tapeout, or fabPrecheckTool = false.";
    noSlot = asix.mkTapeout (
      {
        ip = emptyDirectory;
        pdk = gf180mcu-pdk;
        fab = dieFab;
      }
      // die
    );
  in
  guards {
    fab = withRunner dieFab "TT";
    isBlock = false;
    hasTool = true;
    fabSlot = "0p5x0p5";
  } == [ "mkVerify: precheck.runner of the fab is \"TT\". It takes librelane or tt." ]
  &&
    guards {
      fab = withRunner dieFab "tt";
      isBlock = false;
      hasTool = true;
      fabSlot = "0p5x0p5";
    } == [
      "mkVerify: precheck.runner tt needs a block fab. Use a block fab, or set fabPrecheckTool = false."
    ]
  &&
    guards {
      fab = dieFab;
      isBlock = false;
      hasTool = true;
      fabSlot = null;
    } == [ slotMsg ]
  &&
    guards {
      fab = dieFab;
      isBlock = false;
      hasTool = true;
      fabSlot = "0p5x0p5";
    } == [ ]
  &&
    guards {
      fab = tt;
      isBlock = true;
      hasTool = true;
      fabSlot = null;
    } == [ ]
  &&
    guards {
      fab = withRunner dieFab "TT";
      isBlock = false;
      hasTool = false;
      fabSlot = null;
    } == [ ]
  && !(verifyOf dieTapeout { }).success
  && !(verifyOf (asix.mkTapeout {
    ip = emptyDirectory;
    pdk = gf180mcu-pdk;
    fab = withRunner dieFab "tt";
    fabSlot = "0p5x0p5";
  }) { }).success
  && (verifyOf dieTapeout { fabPrecheckTool = false; }).success
  && !(verifyOf noSlot { fabPrecheck = false; }).success
  && (verifyOf noSlot {
    fabPrecheck = false;
    fabPrecheckTool = false;
  }).success
  && (verifyOf ttTapeout { fabPrecheck = false; }).success
) "precheck program guards wrong";
runCommand "asix-eval-tests" { } "touch $out"
