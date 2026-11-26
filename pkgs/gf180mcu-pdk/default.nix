{
  lib,
  stdenvNoCC,
  fetchurl,
  zstd,
  cellLib ? "gf180mcu_fd_sc_mcu7t5v0",
  siteName ? "GF018hv5v_mcu_sc7",
  libCorner ? "tt_025C_3v30",
  variant ? "gf180mcuD",
}:

assert lib.assertMsg (
  variant == "gf180mcuD"
) "gf180mcu-pdk: stack options and drcTables are for gf180mcuD";
let
  tag = "gf180mcu-2fdf40d5736413bb321c31418462aefc17b919b8";
  asset =
    name: hash:
    fetchurl {
      url = "https://github.com/fossi-foundation/ciel-releases/releases/download/${tag}/${name}.tar.zst";
      inherit hash;
    };
  srcs = [
    (asset "common" "sha256-uMDcheKQjgTa9+UjF+1VdeAtH58gmORNIuwZgF0wqu0=")
    (asset "gf180mcu_fd_pr" "sha256-9cUyH5xxawzOYM075Y8Rqyp9wYpZOtEcAUASxF1Fg4w=")
    (asset "gf180mcu_fd_io" "sha256-U6Gct6Uc7AJmwPO2OMW+D5oXyOaZG1pnoXSCk+F7Mmo=")
    (asset "gf180mcu_fd_ip_sram" "sha256-gMBew3G7WAnHqhEFT1rvv+j2Lz0vCgUs/kLIfeaiXTA=")
    (asset "gf180mcu_fd_sc_mcu7t5v0" "sha256-+XJRQJ4uw+iyqwn8AyVzWC8bpGkOqO2gYrTX9n6YfSk=")
    (asset "gf180mcu_fd_sc_mcu9t5v0" "sha256-ub+9BF4+NBQEE0LLnK5lfjdiWSax6EDOw22F0VdBUDM=")
  ];
in
stdenvNoCC.mkDerivation {
  pname = "gf180mcu-pdk";
  version = "0-unstable-2026-11-20";

  dontUnpack = true;
  dontConfigure = true;
  dontBuild = true;
  nativeBuildInputs = [ zstd ];

  installPhase = ''
    runHook preInstall
    mkdir -p $out/share/pdk
    for s in ${lib.concatStringsSep " " srcs}; do
      tar --zstd -xf $s -C $out/share/pdk ${variant}
    done
    # The script spaces dummy Metal5 by 2 um for the 30K top metal (DM.2c). The 11K top metal takes 1.2 um (DM.2a), as the lower metals.
    chmod u+w $out/share/pdk/${variant}/libs.tech/klayout/tech/scripts/fill_metal.rb
    substituteInPlace $out/share/pdk/${variant}/libs.tech/klayout/tech/scripts/fill_metal.rb \
      --replace-fail '"Metal5" => 2' '"Metal5" => 1.2'
    runHook postInstall
  '';

  passthru = {
    inherit
      cellLib
      siteName
      libCorner
      variant
      ;
    pdkName = "gf180mcu";
    pdkPath = "share/pdk/${variant}";
    techLef = "techlef/${cellLib}__nom.tlef";
    ioLib = "gf180mcu_fd_io";
    # Libs that Magic extracts from their GDS layout for LVS. The other hard libs stay abstract.
    extractFullLibs = [ "gf180mcu_fd_io" ];
    # Power pad cells and the name of the supply pin of each. The pad link check follows the metal from the
    # first layer of the stack upward.
    ioPowerCells = {
      gf180mcu_fd_io__dvdd = "DVDD";
      gf180mcu_fd_io__dvss = "DVSS";
    };
    ioPowerLinkStack = [
      "Metal2"
      "Via2"
      "Metal3"
      "Via3"
      "Metal4"
      "Via4"
      "Metal5"
    ];
    sramLib = "gf180mcu_fd_ip_sram";
    # Wire RC for the PnR estimate, from the PDK LibreLane config. Resistance in ohm per um and capacitance
    # in pF per um, as strings with the digits of that file. Via values are the nominal corner.
    layersRc = {
      Metal2 = {
        res = "2.25636E-01";
        cap = "1.35357E-04";
      };
      Metal3 = {
        res = "2.25636E-01";
        cap = "1.46141E-04";
      };
      Metal4 = {
        res = "2.25636E-01";
        cap = "1.50688E-04";
      };
      Metal5 = {
        res = "5.85545E-02";
        cap = "1.55595E-04";
      };
    };
    viasR = {
      Via1 = "4.5";
      Via2 = "4.5";
      Via3 = "4.5";
      Via4 = "4.5";
    };
    wireRcLayers = {
      signal = [
        "Metal2"
        "Metal3"
        "Metal4"
      ];
      clock = [
        "Metal2"
        "Metal3"
        "Metal4"
      ];
    };
    # Cells and values for the PnR scripts, from libs.tech/librelane/config.tcl and the config.tcl of the cell library.
    # A pin list holds the cell pins that join the net of the same kind.
    stdCells = {
      tieHi = {
        cell = "${cellLib}__tieh";
        pin = "Z";
      };
      tieLo = {
        cell = "${cellLib}__tiel";
        pin = "ZN";
      };
      buffer = {
        cell = "${cellLib}__buf_1";
        input = "I";
        output = "Z";
      };
      tap = "${cellLib}__filltie";
      tapDistanceUm = 20;
      endcap = "${cellLib}__endcap";
      clockRoot = "${cellLib}__clkbuf_16";
      clockBuffers = [
        "${cellLib}__clkbuf_2"
        "${cellLib}__clkbuf_4"
        "${cellLib}__clkbuf_8"
      ];
      diode = "${cellLib}__antenna";
      fill = [
        "${cellLib}__fillcap_*"
        "${cellLib}__fill_*"
      ];
      dontUse = [ ];
      powerPins = [
        "VDD"
        "VNW"
      ];
      groundPins = [
        "VSS"
        "VPW"
      ];
      railLayer = "Metal1";
      railWidthUm = 0.6;
      routeMinLayer = "Metal2";
    };
    # Options for the gf180mcu.drc deck. gf180mcuD has 5 metal layers and an 11K top metal option.
    # drcKlayout.nix adds decks=<tag> for each drcTables entry.
    klayoutDrcOptions = {
      run_mode = "deep";
      metal_top = "11K";
      metal_level = "5LM";
      mim_option = "B";
    };
    # Options for the gf180mcu.lvs deck. combine stays off. With combine=true the SRAM comparison does not finish.
    # purge removes the empty antenna circuit that the layout holds. A connection mismatch stays.
    klayoutLvsOptions = {
      run_mode = "deep";
      metal_top = "11K";
      metal_level = "5LM";
      mim_option = "B";
      purge = "true";
    };
    tech = {
      magicrc = "libs.tech/magic/${variant}.magicrc";
      netgenSetup = "libs.tech/netgen/${variant}_setup.tcl";
      klayoutDrcDeck = "libs.tech/klayout/tech/drc/gf180mcu.drc";
      klayoutLvs = "libs.tech/klayout/tech/lvs/gf180mcu.lvs";
      klayoutDefMap = "libs.tech/klayout/tech/gf180mcu.map";
      klayoutFiller = "libs.tech/klayout/tech/scripts/fill_all.rb";
      # Directory with the seal ring PCell package.
      klayoutSealRing = "libs.tech/klayout/tech/pymacros";
    };
    # The seal ring PCell: package, library and cell name.
    sealRingPcell = {
      module = "sealring_cells";
      library = "gf180mcu_sealring";
      cell = "sealring";
    };
    # PCell options for the seal ring. The ring is 16 um wide.
    sealRingOptions = {
      metal_level = "Metal5";
      sealring_type = "bonding";
    };
    # Ring width plus 10 um spacing to the design (GR.2).
    sealRingMarginUm = 26;
    # Per-layer routing capacity adjustments (0.0 = full, 1.0 = blocked)
    tileLayerAdjustments = { };
    topLayerAdjustments = { };
    commentLayer = {
      layer = 236;
      datatype = 0;
    };
    # Deck tags to run as separate nodes. Each metal, via, dummy and slot tag gates on metal_level,
    # and metaltop_30k gates on metal_top. Tags that do nothing at 5LM and 11K are left out.
    # antenna and density have their own lists.
    drcTables = [
      "comp"
      "contact"
      "geom"
      "dnwell"
      "ldnmos"
      "ldpmos"
      "lvpwell"
      "nat"
      "nwell"
      "nplus"
      "pplus"
      "poly2"
      "pres"
      "hres"
      "lres"
      "sab"
      "esd"
      "efuse"
      "drc_bjt"
      "lvs_bjt"
      "dualgate"
      "sram_3p3"
      "sram_5p0"
      "mcell"
      "otp_mk"
      "ymtp_mk"
      "mim"
      "cup"
      "guard_ring"
      "metal1"
      "metal2"
      "metal3"
      "metal4"
      "metaltop"
      "via1"
      "via2"
      "via3"
      "via4"
      "dummy_comp"
      "dummy_poly2"
      "dummy_exclude"
      "dummy_metal1"
      "dummy_metal2"
      "dummy_metal3"
      "dummy_metal4"
      "dummy_metal5"
      "mslot1"
      "mslot2"
      "mslot3"
      "mslot4"
      "mslot5"
    ];
    # Rules that the open deck lacks. The decks are asix scripts that mkVerify runs as DRC nodes.
    klayoutExtraDrc = {
      dummy-metal = ../../nix/scripts/signoff/klayout/gf180mcu_dummy_metal.drc;
    };
    # The antenna diode cell. The LVS deck extracts these diodes in the parent cell.
    antennaCell = "${cellLib}__antenna";
    klayoutAntennaDecks = [ "antenna" ];
    klayoutDensityDecks = [ "density" ];
    # LEF layer name -> GDS layer/datatype mapping for KLayout DEF->GDS
    lefGdsLayers = {
      Poly2 = {
        layer = 30;
        datatype = 0;
      };
      CON = {
        layer = 33;
        datatype = 0;
      };
      Metal1 = {
        layer = 34;
        datatype = 0;
      };
      Via1 = {
        layer = 35;
        datatype = 0;
      };
      Metal2 = {
        layer = 36;
        datatype = 0;
      };
      Via2 = {
        layer = 38;
        datatype = 0;
      };
      Metal3 = {
        layer = 42;
        datatype = 0;
      };
      Via3 = {
        layer = 40;
        datatype = 0;
      };
      Metal4 = {
        layer = 46;
        datatype = 0;
      };
      Via4 = {
        layer = 41;
        datatype = 0;
      };
      Metal5 = {
        layer = 81;
        datatype = 0;
      };
    };
  };

  meta = {
    description = "GlobalFoundries GF180MCU 180nm PDK (ciel open_pdks build)";
    homepage = "https://github.com/fossi-foundation/ciel-releases";
    license = lib.licenses.asl20;
    platforms = lib.platforms.all;
  };
}
