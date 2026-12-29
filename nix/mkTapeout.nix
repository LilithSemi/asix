# mkTapeout is a generic ASIC tapeout flow: synthesis, PnR and GDS generation.
#
# Supports both flat and hierarchical (macro-based) flows.
# In hierarchical mode, specified modules are hardened as macros
# first, then assembled into the top-level chip.
#
# Usage:
#   asix.mkTapeout {
#     ip = myIp;                  # Derivation with RTL + synthesis/PnR scripts
#     topCell = "MySoC";
#     pdk = gf180mcu-pdk;
#     fab = asix.fabs.wafer-space.gf180mcuD;   # optional, adds seal ring and ID cell
#     fabBlock = "1x1";           # block fab only, instead of fabSlot
#     sealRing = true;            # PDK seal ring when the fab draws none, false turns it off
#     clockPort = "clk";          # clock port for the generated SDC, used when the IP has no <topCell>.sdc
#     coreMarginUm = 26;          # die edge to PnR die, at least the PDK ring margin
#     clockPeriodNs = 20;
#     # Optional hierarchical hardening
#     macros = [ "Core" "Cache" ];
#   }
#
# With the PDK seal ring, the PnR die is the die inset by the margin on each side.
# It is smaller than the die by 2 x margin (52 um for gf180mcu), and all PnR
# coordinates move by the margin. The ring needs dieWidthUm and dieHeightUm
# (or a fabSlot). Without them, set sealRing = false.
#
# A fab of kind block owns the chip. The design is one block of the fab, picked with fabBlock.
# The PnR die is the full block with its origin at 0 0, and the flow adds no seal ring, ID cells,
# stamp or fill. The flow draws the boundary layer over the block and exports the DEF template
# of the block as DEF_TEMPLATE for the pnr.tcl. POWER_NET, GROUND_NET and POWER_PIN_LAYER give
# the names and the layer of the power pins.
#
# Outputs:
#   $out/<top>_final.def: Routed layout (DEF)
#   $out/<top>_final.v: Post-PnR netlist
#   $out/<top>.gds: Final GDS
#   $out/<top>.lef: Abstract LEF of the block (block fab only)
#   $out/macros/: Per-macro artifacts (LEF, LIB, DEF, GDS)
#   $out/timing.rpt: Timing report
#   $out/area.rpt: Area report
#   $out/power.rpt: Power report
{
  lib,
  stdenv,
  yosys,
  openroad,
  klayout,
  streamoutKlayout,
}:

lib.extendMkDerivation {
  constructDrv = stdenv.mkDerivation;

  excludeDrvArgNames = [
    "ip"
    "topCell"
    "pdk"
    "cellLib"
    "libCorner"
    "techLef"
    "clockPeriodNs"
    "clockPort"
    "coreUtilization"
    "macros"
    "macroUtilization"
    "macroHaloUm"
    "fab"
    "fabSlot"
    "fabBlock"
    "fill"
    "sealRing"
    "coreMarginUm"
    "dieWidthUm"
    "dieHeightUm"
    "placementDensity"
    "detailedRouteIter"
    "layerAdjustments"
    "analogGdsPaths"
  ];

  extendDrvArgs =
    finalAttrs:
    {
      name ? "asix-tapeout",
      ip,
      topCell ? "top",
      pdk,
      cellLib ? pdk.cellLib or "default",
      libCorner ? pdk.libCorner or "",
      techLef ? pdk.techLef or "",
      clockPeriodNs ? 20,
      clockPort ? "clk",
      coreUtilization ? 0.5,
      macros ? [ ],
      macroUtilization ? 0.6,
      macroHaloUm ? 10,
      fab ? null,
      fabSlot ? null,
      fabBlock ? null,
      fill ? true,
      sealRing ? true,
      coreMarginUm ? null,
      dieWidthUm ? null,
      dieHeightUm ? null,
      placementDensity ? 0.5,
      detailedRouteIter ? 64,
      layerAdjustments ? pdk.tileLayerAdjustments or { },
      analogGdsPaths ? [ ],
      ...
    }@args:

    assert lib.assertMsg (clockPeriodNs > 0) "mkTapeout: clockPeriodNs must be > 0";
    assert lib.assertMsg (
      coreUtilization > 0.0 && coreUtilization <= 1.0
    ) "mkTapeout: coreUtilization must be in (0, 1]";
    assert lib.assertMsg (fabSlot == null || fab != null) "mkTapeout: fabSlot needs fab";
    assert lib.assertMsg (
      fabSlot == null || (fab.kind or "die") == "die"
    ) "mkTapeout: fabSlot needs a fab of kind die";
    assert lib.assertMsg (
      fabBlock == null || (fab != null && (fab.kind or "die") == "block")
    ) "mkTapeout: fabBlock needs a fab of kind block";
    assert lib.assertMsg (
      fab == null || (fab.kind or "die") != "block" || fabBlock != null
    ) "mkTapeout: fab ${fab.name} is a block fab and needs fabBlock";
    assert lib.assertMsg (
      fabBlock == null || fab.blocks ? ${fabBlock}
    ) "mkTapeout: fab ${fab.name} has no block ${toString fabBlock}";
    assert lib.assertMsg (
      fabBlock == null || fab ? topCellPattern
    ) "mkTapeout: block fab ${fab.name} has no topCellPattern";
    assert lib.assertMsg (
      fabBlock == null || coreMarginUm == null
    ) "mkTapeout: coreMarginUm has no effect for a block fab, the PnR die is the full block";
    assert lib.assertMsg (
      fabBlock == null
      || (
        if lib.hasSuffix "*" fab.topCellPattern then
          lib.hasPrefix (lib.removeSuffix "*" fab.topCellPattern) topCell
        else
          topCell == fab.topCellPattern
      )
    ) "mkTapeout: topCell ${topCell} does not match ${fab.topCellPattern} of fab ${fab.name}";
    assert lib.assertMsg (
      fab == null || fab.pdkVariant == pdk.variant
    ) "mkTapeout: fab ${fab.name} needs PDK ${fab.pdkVariant}, not ${pdk.variant}";
    assert lib.assertMsg (
      fabSlot == null || fab.slots ? ${fabSlot}
    ) "mkTapeout: fab ${fab.name} has no slot ${toString fabSlot}";
    assert lib.assertMsg
      (
        fabSlot == null
        ||
          (dieWidthUm == null || dieWidthUm == fab.slots.${fabSlot}.w)
          && (dieHeightUm == null || dieHeightUm == fab.slots.${fabSlot}.h)
      )
      "mkTapeout: dieWidthUm and dieHeightUm must match slot ${toString fabSlot} of fab ${fab.name}, or be left out";
    assert lib.assertMsg
      (
        fabBlock == null
        ||
          (dieWidthUm == null || dieWidthUm == fab.blocks.${fabBlock}.w)
          && (dieHeightUm == null || dieHeightUm == fab.blocks.${fabBlock}.h)
      )
      "mkTapeout: dieWidthUm and dieHeightUm must match block ${toString fabBlock} of fab ${fab.name}, or be left out";

    let
      isHierarchical = macros != [ ];

      rcTclText = import ./lib/rcTcl.nix { inherit lib; } pdk;
      rcTcl = if rcTclText == null then null else builtins.toFile "rc.tcl" rcTclText;

      pdkEnv = import ./lib/pdkEnv.nix { inherit lib; } {
        inherit
          pdk
          cellLib
          libCorner
          techLef
          ;
      };
      inherit (pdkEnv)
        libsRef
        resolveTechLef
        exportLibDirs
        ;
      resolveLib = ''
        LIB_FILE=$(find ${libsRef}/lib -name '*__${libCorner}.lib' -print -quit)
        if [ -z "$LIB_FILE" ]; then
          echo "mkTapeout: no liberty for corner '${libCorner}' in ${libsRef}/lib" >&2
          exit 1
        fi
      '';

      # Resolve die dimensions from fab slot or explicit values
      fabRules = if fab == null then { } else fab;
      isBlock = fabBlock != null;
      blockRules =
        if isBlock then
          {
            powerPins = fab.blocks.${fabBlock}.powerPins or fab.powerPins;
            forbiddenLayers = fab.blocks.${fabBlock}.forbiddenLayers or fab.forbiddenLayers;
          }
        else
          null;
      slotDims =
        if fabSlot != null then
          fab.slots.${fabSlot}
        else if isBlock then
          fab.blocks.${fabBlock}
        else
          null;
      sealRingWidth = fabRules.sealRing.width or 0;
      effectiveDieWidthUm =
        if dieWidthUm != null then
          dieWidthUm
        else if slotDims != null then
          slotDims.w
        else
          null;
      effectiveDieHeightUm =
        if dieHeightUm != null then
          dieHeightUm
        else if slotDims != null then
          slotDims.h
        else
          null;
      # User area is die minus seal ring on each side
      userWidthUm = if effectiveDieWidthUm != null then effectiveDieWidthUm - 2 * sealRingWidth else null;
      userHeightUm =
        if effectiveDieHeightUm != null then effectiveDieHeightUm - 2 * sealRingWidth else null;

      # KLayout LEF/DEF layer map. The PDK map also carries the pin, label and
      # die area purposes. Without one, map every PDK layer to its datatype.
      lefGdsMapFile =
        if (pdk.tech.klayoutDefMap or null) != null then
          "${pdk}/${pdk.pdkPath}/${pdk.tech.klayoutDefMap}"
        else
          builtins.toFile "lef-gds.map" (
            lib.concatStringsSep "\n" (
              lib.mapAttrsToList (name: val: "${name} ALL ${toString val.layer} ${toString val.datatype}") (
                pdk.lefGdsLayers or { }
              )
            )
          );

      # The PDK seal ring goes in unless the fab draws its own. The design area then
      # starts designMarginUm inside the die, so the ring and its spacing rules stay clear.
      sealCfg = pdk.tech.klayoutSealRing or null;
      doSealRing = sealRing && sealCfg != null && !(fabRules ? sealRing) && !isBlock;
      sealMarginUm = pdk.sealRingMarginUm or 0;
      designMarginUm =
        if !doSealRing then
          0
        else if coreMarginUm == null then
          sealMarginUm
        else
          coreMarginUm;

      fillScript = pdk.tech.klayoutFiller or null;
      doFill = fill && fillScript != null && !isBlock;
      # The fill script tests a flag with "if $Name", so any string counts as true. A false option stays out.
      fillOptions = lib.concatStringsSep " " (
        lib.mapAttrsToList (k: v: "-rd ${k}=${if v == true then "true" else toString v}") (
          lib.filterAttrs (_: v: v != false && v != "false") (
            (pdk.klayoutFillerOptions or { }) // (fabRules.klayoutFillerOptions or { })
          )
        )
      );

      # Build a single macro
      mkMacro =
        macroModule:
        stdenv.mkDerivation {
          name = "asix-macro-${lib.toLower macroModule}-${topCell}";

          dontUnpack = true;
          dontConfigure = true;

          nativeBuildInputs = [
            yosys
            openroad
          ];

          buildPhase = ''
            runHook preBuild

            ${resolveLib}
            ${exportLibDirs}
            ${resolveTechLef}

            echo "=== Synthesizing macro: ${macroModule} ==="
            if [ -f "${ip}/macros/${macroModule}_synth.tcl" ]; then
              SV_FILE=$(find ${ip}/rtl -name '*.sv' -print -quit 2>/dev/null || find ${ip} -name '*.sv' -print -quit)
              export SV_FILE LIB_FILE
              yosys -c ${ip}/macros/${macroModule}_synth.tcl 2>&1 | tee yosys.log
            fi

            echo "=== PnR macro: ${macroModule} ==="
            if [ -f "${ip}/macros/${macroModule}_pnr.tcl" ] && [ -f "${macroModule}_synth.v" ]; then
              export LIB_FILE TECH_LEF
              export CELL_LEF_DIR="${libsRef}/lef"
              export SITE_NAME="${pdk.siteName or "unit"}"
              export TILE_UTIL="${toString macroUtilization}"
              ${lib.optionalString (rcTcl != null) "export RC_TCL=\"${rcTcl}\""}
              ${lib.concatStringsSep "\n" (
                lib.mapAttrsToList (layer: adj: "export LAYER_ADJ_${layer}=\"${toString adj}\"") layerAdjustments
              )}
              openroad -threads $NIX_BUILD_CORES -exit ${ip}/macros/${macroModule}_pnr.tcl \
                2>&1 | tee openroad.log
            fi

            runHook postBuild
          '';

          installPhase = ''
            runHook preInstall
            mkdir -p $out
            cp ${macroModule}_synth.v $out/ 2>/dev/null || true
            cp ${macroModule}_final.def $out/ 2>/dev/null || true
            cp ${macroModule}_final_pwr.v $out/ 2>/dev/null || true
            cp ${macroModule}.lef $out/ 2>/dev/null || true
            cp ${macroModule}.lib $out/ 2>/dev/null || true
            cp ${macroModule}_timing.rpt $out/ 2>/dev/null || true
            cp ${macroModule}_area.rpt $out/ 2>/dev/null || true
            cp yosys.log $out/ 2>/dev/null || true
            cp openroad.log $out/ 2>/dev/null || true
            cp *.report_failed $out/ 2>/dev/null || true
            cp *.drc.rpt $out/ 2>/dev/null || true
            runHook postInstall
          '';
        };

      macroDerivations = builtins.listToAttrs (
        map (mod: {
          name = mod;
          value = mkMacro mod;
        }) macros
      );

      # Top-level synthesis
      topSynth = stdenv.mkDerivation {
        name = "asix-top-synth-${topCell}";

        dontUnpack = true;
        dontConfigure = true;

        nativeBuildInputs = [ yosys ];

        buildPhase = ''
          runHook preBuild

          ${resolveLib}
          ${exportLibDirs}

          SV_FILE=$(find ${ip}/rtl -name '*.sv' -print -quit 2>/dev/null || find ${ip} -name '*.sv' -print -quit)
          export SV_FILE LIB_FILE

          ${lib.optionalString isHierarchical ''
            # Provide stubs for blackboxed macros
            export STUBS_V="${ip}/stubs.v"
          ''}

          echo "=== Top-level synthesis ==="
          yosys -c ${ip}/synth.tcl 2>&1 | tee yosys.log

          runHook postBuild
        '';

        installPhase = ''
          runHook preInstall
          mkdir -p $out
          cp ${topCell}_synth.v $out/ 2>/dev/null || true
          cp yosys.log $out/ 2>/dev/null || true
          runHook postInstall
        '';
      };

      # Top-level PnR
      topPnr = stdenv.mkDerivation {
        name = "asix-top-pnr-${topCell}";

        dontUnpack = true;
        dontConfigure = true;

        nativeBuildInputs = [ openroad ];

        buildPhase = ''
          runHook preBuild

          ${resolveLib}
          ${exportLibDirs}
          ${resolveTechLef}

          ${lib.optionalString isHierarchical (
            lib.concatMapStringsSep "\n" (mod: ''
              cp ${macroDerivations.${mod}}/${mod}.lef . 2>/dev/null || true
              cp ${macroDerivations.${mod}}/${mod}.lib . 2>/dev/null || true
            '') macros
          )}

          # The SDC of the IP has all its clocks. Without one, a single clock SDC is written.
          if [ -f "${ip}/${topCell}.sdc" ]; then
            echo "Using the SDC of the IP: ${topCell}.sdc"
            cp "${ip}/${topCell}.sdc" constraints.sdc
          else
            echo "Using a single clock SDC on port ${clockPort}"
            cat > constraints.sdc << EOF
          create_clock [get_ports ${clockPort}] -name clk -period ${toString clockPeriodNs}
          set_input_delay 0 -clock clk [all_inputs]
          set_output_delay 0 -clock clk [all_outputs]
          EOF
          fi

          echo "=== Top-level PnR ==="
          export LIB_FILE TECH_LEF
          export CELL_LEF_DIR="${libsRef}/lef"
          export SYNTH_V="${topSynth}/${topCell}_synth.v"
          export SDC_FILE="constraints.sdc"
          ${lib.optionalString (rcTcl != null) "export RC_TCL=\"${rcTcl}\""}
          export SITE_NAME="${pdk.siteName or "unit"}"
          export UTILIZATION="${toString coreUtilization}"
          export MACRO_HALO="${toString macroHaloUm}"
          export PLACEMENT_DENSITY="${toString placementDensity}"
          export DROUTE_END_ITER="${toString detailedRouteIter}"
          ${lib.optionalString (userWidthUm != null && userHeightUm != null) ''
            export DIE_AREA="${toString designMarginUm} ${toString designMarginUm} ${
              toString (userWidthUm - designMarginUm)
            } ${toString (userHeightUm - designMarginUm)}"
          ''}
          ${lib.optionalString isBlock ''
            export DEF_TEMPLATE="${fab.blocks.${fabBlock}.def}"
            export POWER_NET="${blockRules.powerPins.power}"
            export GROUND_NET="${blockRules.powerPins.ground}"
            export POWER_PIN_LAYER="${blockRules.powerPins.layer}"
          ''}
          ${lib.concatStringsSep "\n" (
            lib.mapAttrsToList (layer: adj: "export LAYER_ADJ_${layer}=\"${toString adj}\"") layerAdjustments
          )}

          openroad -threads $NIX_BUILD_CORES -exit ${ip}/pnr.tcl \
            2>&1 | tee openroad.log

          runHook postBuild
        '';

        installPhase = ''
          runHook preInstall
          mkdir -p $out
          cp ${topCell}_final.def $out/ 2>/dev/null || true
          cp ${topCell}_final.v $out/ 2>/dev/null || true
          cp ${topCell}_final_pwr.v $out/ 2>/dev/null || true
          cp timing.rpt $out/ 2>/dev/null || true
          cp area.rpt $out/ 2>/dev/null || true
          cp power.rpt $out/ 2>/dev/null || true
          cp openroad.log $out/ 2>/dev/null || true
          cp *.report_failed $out/ 2>/dev/null || true
          cp *.drc.rpt $out/ 2>/dev/null || true
          runHook postInstall
        '';
      };

      # The abstract LEF of a block. The fab precheck reads its pins.
      topLef = stdenv.mkDerivation {
        name = "asix-top-lef-${topCell}";

        dontUnpack = true;
        dontConfigure = true;

        nativeBuildInputs = [ openroad ];

        buildPhase = ''
          runHook preBuild
          ${resolveTechLef}
          TECH_LEF="$TECH_LEF" \
          CELL_LEF_DIR="${libsRef}/lef" \
          EXTRA_LEFS="${lib.concatMapStringsSep " " (mod: "${macroDerivations.${mod}}/${mod}.lef") macros}" \
          DEF_FILE="${topPnr}/${topCell}_final.def" \
          OUT_LEF="${topCell}.lef" \
          openroad -exit ${./scripts/abstract_lef.tcl}
          # The fab precheck reads RECT lines with one space after the keyword.
          sed -i "s/^\( *\)RECT  */\1RECT /" "${topCell}.lef"
          for pin in "${blockRules.powerPins.power} POWER" "${blockRules.powerPins.ground} GROUND"; do
            set -- $pin
            awk -v p="$1" -v u="$2" '
              $1 == "PIN" && $2 == p { inpin = 1 }
              inpin && $1 == "USE" && $2 == u { ok = 1 }
              $1 == "END" && $2 == p { inpin = 0 }
              END { exit !ok }' "${topCell}.lef" || {
              echo "the LEF has no pin $1 with USE $2" >&2
              exit 1
            }
          done
          runHook postBuild
        '';

        installPhase = ''
          runHook preInstall
          mkdir -p $out
          cp ${topCell}.lef $out/
          runHook postInstall
        '';
      };

      macroStreamouts = lib.mapAttrs (
        mod: drv:
        streamoutKlayout {
          name = mod;
          inherit
            pdk
            cellLib
            libCorner
            techLef
            ;
          def = "${drv}/${mod}_final.def";
          layerMap = lefGdsMapFile;
        }
      ) macroDerivations;

      topStreamout = streamoutKlayout {
        name = topCell;
        inherit
          pdk
          cellLib
          libCorner
          techLef
          ;
        def = "${topPnr}/${topCell}_final.def";
        macroGds = map (mod: "${macroStreamouts.${mod}}/${mod}.gds") macros;
        macroLef = map (mod: "${macroDerivations.${mod}}/${mod}.lef") macros;
        layerMap = lefGdsMapFile;
      };

      cells =
        lib.mapAttrs (mod: drv: {
          kind = "macro";
          def = "${drv}/${mod}_final.def";
          gds = "${macroStreamouts.${mod}}/${mod}.gds";
          netlist = "${drv}/${mod}_final_pwr.v";
          lef = "${drv}/${mod}.lef";
        }) macroDerivations
        // {
          top = {
            kind = "top";
            def = "${topPnr}/${topCell}_final.def";
            gds = "${topStreamout}/${topCell}.gds";
            netlist = "${topPnr}/${topCell}_final_pwr.v";
            lef = null;
          };
        };
    in
    assert lib.assertMsg (!doSealRing || (effectiveDieWidthUm != null && effectiveDieHeightUm != null))
      "mkTapeout: the PDK seal ring needs the die size. Set dieWidthUm and dieHeightUm, or a fabSlot, or set sealRing = false.";
    assert lib.assertMsg (!doSealRing || designMarginUm >= sealMarginUm)
      "mkTapeout: coreMarginUm ${toString coreMarginUm} um is below the ${toString sealMarginUm} um that the seal ring and its spacing rules need. Raise coreMarginUm, or set sealRing = false.";
    assert lib.assertMsg (
      !doSealRing || (userWidthUm > 2 * designMarginUm && userHeightUm > 2 * designMarginUm)
    ) "mkTapeout: the die is too small for a ${toString designMarginUm} um margin on each side";
    assert lib.assertMsg (
      coreMarginUm == null || doSealRing
    ) "mkTapeout: coreMarginUm has no effect without the PDK seal ring";
    builtins.removeAttrs args [
      "ip"
      "topCell"
      "pdk"
      "cellLib"
      "libCorner"
      "techLef"
      "clockPeriodNs"
      "clockPort"
      "coreUtilization"
      "macros"
      "macroUtilization"
      "macroHaloUm"
      "fab"
      "fabSlot"
      "fabBlock"
      "fill"
      "sealRing"
      "coreMarginUm"
      "dieWidthUm"
      "dieHeightUm"
      "placementDensity"
      "detailedRouteIter"
      "layerAdjustments"
      "analogGdsPaths"
    ]
    // {
      inherit name;
      dontUnpack = true;
      dontConfigure = true;

      nativeBuildInputs = (args.nativeBuildInputs or [ ]) ++ [
        klayout
      ];

      buildPhase = ''
        runHook preBuild

        set -o pipefail

        cp ${topStreamout}/${topCell}.gds ${topStreamout}/klayout.log .
        chmod u+w ${topCell}.gds klayout.log

        ${lib.optionalString doSealRing ''
          echo "=== Seal ring ==="
          GDS_FILE="${topCell}.gds" \
          TOP_CELL="${topCell}" \
          DIE_W_UM="${toString effectiveDieWidthUm}" \
          DIE_H_UM="${toString effectiveDieHeightUm}" \
          SEAL_MARGIN_UM="${toString sealMarginUm}" \
          SEAL_PYMACROS="${pdk}/${pdk.pdkPath}/${sealCfg}" \
          SEAL_MODULE="${pdk.sealRingPcell.module}" \
          SEAL_LIBRARY="${pdk.sealRingPcell.library}" \
          SEAL_CELL="${pdk.sealRingPcell.cell}" \
          SEAL_PARAMS=${lib.escapeShellArg (builtins.toJSON (pdk.sealRingOptions or { }))} \
          QT_QPA_PLATFORM=offscreen \
          klayout -b -r ${./scripts/seal_ring.py} \
            2>&1 | tee -a klayout.log
        ''}

        ${lib.optionalString (!isBlock) ''
          echo "=== Stamp Nix store path ==="

          GDS_FILE="${topCell}.gds" \
          STAMP_TEXT="$out" \
          TOP_CELL="${topCell}" \
          LAYER="${toString (pdk.commentLayer.layer or 236)}" \
          DATATYPE="${toString (pdk.commentLayer.datatype or 0)}" \
          X_OFFSET="${toString ((if doSealRing then sealMarginUm else 0) + 50)}" \
          Y_OFFSET="${toString ((if doSealRing then sealMarginUm else 0) + 50)}" \
          QT_QPA_PLATFORM=offscreen \
          klayout -b -r ${./scripts/stamp_text.py} \
            2>&1 | tee -a klayout.log
        ''}

        ${lib.optionalString isBlock ''
          echo "=== Block boundary ==="
          GDS_FILE="${topCell}.gds" \
          TOP_CELL="${topCell}" \
          BLOCK_W_UM="${toString effectiveDieWidthUm}" \
          BLOCK_H_UM="${toString effectiveDieHeightUm}" \
          LAYER="${toString fab.boundaryLayer.layer}" \
          DATATYPE="${toString fab.boundaryLayer.datatype}" \
          QT_QPA_PLATFORM=offscreen \
          klayout -b -r ${./scripts/block_boundary.py} \
            2>&1 | tee -a klayout.log
        ''}

        ${lib.optionalString
          (!isBlock && fab != null && effectiveDieWidthUm != null && effectiveDieHeightUm != null)
          ''
            echo "=== Fab finalize ==="

            GDS_FILE="${topCell}.gds" \
            TOP_CELL="${topCell}" \
            DIE_W_UM="${toString effectiveDieWidthUm}" \
            DIE_H_UM="${toString effectiveDieHeightUm}" \
            ${lib.optionalString (fabRules ? sealRing) ''SEAL_LAYER="${toString fabRules.sealRing.layer}"''} \
            ${
              lib.optionalString (fabRules ? sealRing) ''SEAL_DATATYPE="${toString fabRules.sealRing.datatype}"''
            } \
            ${
              lib.optionalString (fabRules ? sealRing) ''SEAL_WIDTH_UM="${toString fabRules.sealRing.width}"''
            } \
            ${
              lib.optionalString (
                fabRules ? idCells
              ) "ID_CELLS=${lib.escapeShellArg (builtins.toJSON fabRules.idCells)}"
            } \
            QT_QPA_PLATFORM=offscreen \
            klayout -b -r ${./scripts/fab_finalize.py} \
              2>&1 | tee -a klayout.log
          ''
        }

        ${lib.optionalString (analogGdsPaths != [ ]) ''
          echo "=== Merge analog GDS ==="
          if [ -f "${ip}/klayout/gds_merge.py" ]; then
            QT_QPA_PLATFORM=offscreen \
            klayout -b -r ${ip}/klayout/gds_merge.py 2>&1 | tee -a klayout.log
          else
            echo "mkTapeout: ${ip}/klayout/gds_merge.py is missing, analog GDS not merged"
          fi
        ''}

        ${lib.optionalString doFill ''
          echo "=== Fill ==="
          QT_QPA_PLATFORM=offscreen \
          klayout -b -zz \
            -r "${pdk}/${pdk.pdkPath}/${fillScript}" \
            -rd input="${topCell}.gds" \
            -rd output="${topCell}_fill.gds" \
            -rd threads=$NIX_BUILD_CORES \
            ${fillOptions} \
            2>&1 | tee -a klayout.log
          if [ ! -s "${topCell}_fill.gds" ]; then
            echo "mkTapeout: fill wrote no GDS" >&2
            exit 1
          fi
          mv "${topCell}_fill.gds" "${topCell}.gds"

          echo "=== Prune empty fill cells ==="
          GDS_FILE="${topCell}.gds" \
          TOP_CELL="${topCell}" \
          QT_QPA_PLATFORM=offscreen \
          klayout -b -r ${./scripts/prune_top_cells.py} \
            2>&1 | tee -a klayout.log
        ''}

        echo "=== DRC ==="
        if [ -f "${ip}/klayout/drc.py" ]; then
          QT_QPA_PLATFORM=offscreen \
          klayout -b -r ${ip}/klayout/drc.py 2>&1 | tee -a klayout.log
        fi

        runHook postBuild
      '';

      installPhase = ''
        runHook preInstall
        mkdir -p $out

        # Macro artifacts
        ${lib.optionalString isHierarchical ''
          mkdir -p $out/macros
          ${lib.concatMapStringsSep "\n" (mod: ''
            cp -r ${macroDerivations.${mod}}/* $out/macros/ 2>/dev/null || true
          '') macros}
        ''}

        # Top-level synthesis
        cp ${topSynth}/${topCell}_synth.v $out/ 2>/dev/null || true
        cp ${topSynth}/yosys.log $out/yosys.log 2>/dev/null || true

        # Top-level PnR
        cp ${topPnr}/${topCell}_final.def $out/ 2>/dev/null || true
        cp ${topPnr}/${topCell}_final.v $out/ 2>/dev/null || true
        cp ${topPnr}/${topCell}_final_pwr.v $out/ 2>/dev/null || true
        cp ${topPnr}/timing.rpt $out/ 2>/dev/null || true
        cp ${topPnr}/area.rpt $out/ 2>/dev/null || true
        cp ${topPnr}/power.rpt $out/ 2>/dev/null || true
        cp ${topPnr}/openroad.log $out/ 2>/dev/null || true

        # GDS + verification
        cp ${topCell}.gds $out/ 2>/dev/null || true
        ${lib.optionalString isBlock "cp ${topLef}/${topCell}.lef $out/"}
        cp ${topCell}_drc.xml $out/ 2>/dev/null || true
        cp klayout.log $out/ 2>/dev/null || true

        runHook postInstall
      '';

      passthru = {
        inherit
          ip
          pdk
          cellLib
          libCorner
          techLef
          fab
          fabSlot
          fabBlock
          topCell
          analogGdsPaths
          doFill
          blockRules
          effectiveDieWidthUm
          effectiveDieHeightUm
          rcTcl
          clockPeriodNs
          coreUtilization
          topSynth
          topPnr
          topStreamout
          cells
          ;
        topLef = if isBlock then "${topLef}/${topCell}.lef" else null;
        inherit (finalAttrs) name;
        layerMap = lefGdsMapFile;
      }
      // lib.optionalAttrs isHierarchical {
        inherit macroDerivations macroStreamouts;
      }
      // (args.passthru or { });
    };
}
