{
  lib,
  stdenvNoCC,
  fetchurl,
  zstd,
  cellLib ? "sky130_fd_sc_hd",
  siteName ? "unithd",
  libCorner ? "tt_025C_1v80",
  variant ? "sky130A",
}:

let
  tag = "sky130-2fdf40d5736413bb321c31418462aefc17b919b8";
  asset =
    name: hash:
    fetchurl {
      url = "https://github.com/fossi-foundation/ciel-releases/releases/download/${tag}/${name}.tar.zst";
      inherit hash;
    };
  srcs = [
    (asset "common" "sha256-7X/8+jIlBMhozGxUeMnz5vN1kmTsD/hQBI4wgTSCTnY=")
    (asset "sky130_fd_pr" "sha256-j8MMUooxm+srvZQ6F3M1nCq+FrNLB3hUG/H0qcDIdD0=")
    (asset "sky130_fd_io" "sha256-G5BxpFky3sb0CrJon5qIEWdiYN/2KIM7ThJg/wxPis0=")
    (asset "sky130_fd_sc_hd" "sha256-56nGdfvWxpEGqNL3z7EBV6pyGCzjVzSGxezj+xU1U0E=")
    (asset "sky130_sram_macros" "sha256-q0VPMzD4sIwfemSSz6o9ZXpxH3vrBokKg/fu8K2fBEk=")
  ];
in
stdenvNoCC.mkDerivation {
  pname = "sky130-pdk";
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
    runHook postInstall
  '';

  passthru = {
    inherit
      cellLib
      siteName
      libCorner
      variant
      ;
    pdkName = "sky130";
    pdkPath = "share/pdk/${variant}";
    techLef = "techlef/${cellLib}__nom.tlef";
    ioLib = "sky130_fd_io";
    extractFullLibs = [ ];
    sramLib = "sky130_sram_macros";
    # The PDK LibreLane config has no layer RC values, so the tech LEF values stay in use.
    layersRc = null;
    viasR = null;
    wireRcLayers = {
      signal = [ "met2" ];
      clock = [ "met5" ];
    };
    # Cells and values for the PnR scripts, from libs.tech/librelane/config.tcl, the config.tcl of the cell
    # library and its pnr_excluded.cells for dontUse.
    # A pin list holds the cell pins that join the net of the same kind.
    stdCells = {
      tieHi = {
        cell = "${cellLib}__conb_1";
        pin = "HI";
      };
      tieLo = {
        cell = "${cellLib}__conb_1";
        pin = "LO";
      };
      buffer = {
        cell = "${cellLib}__buf_2";
        input = "A";
        output = "X";
      };
      tap = "${cellLib}__tapvpwrvgnd_1";
      tapDistanceUm = 13;
      endcap = "${cellLib}__decap_3";
      clockRoot = "${cellLib}__clkbuf_16";
      clockBuffers = [
        "${cellLib}__clkbuf_2"
        "${cellLib}__clkbuf_4"
        "${cellLib}__clkbuf_8"
      ];
      diode = "${cellLib}__diode_2";
      fill = [ "${cellLib}__fill_*" ];
      dontUse = [
        "${cellLib}__lpflow_*"
        "${cellLib}__probe*"
      ];
      powerPins = [
        "VPWR"
        "VPB"
      ];
      groundPins = [
        "VGND"
        "VNB"
      ];
      railLayer = "met1";
      railWidthUm = 0.48;
      routeMinLayer = "met1";
    };
    klayoutDrcOptions = {
      feol = "true";
      beol = "true";
      offgrid = "true";
    };
    tech = {
      magicrc = "libs.tech/magic/${variant}.magicrc";
      netgenSetup = "libs.tech/netgen/${variant}_setup.tcl";
      klayoutDrcDeck = "libs.tech/klayout/drc/${variant}_mr.drc";
      klayoutLvs = "libs.tech/klayout/lvs/run_lvs.py";
      klayoutDefMap = "libs.tech/klayout/tech/${variant}.map";
      klayoutFiller = null;
      klayoutSealRing = null;
    };
    sealRingOptions = { };
    sealRingMarginUm = 0;
    klayoutExtraDrc = { };
    antennaCell = null;
    tileLayerAdjustments = { };
    topLayerAdjustments = { };
    drcTables = [ ];
    commentLayer = {
      layer = 236;
      datatype = 0;
    };
    # LEF layer name -> GDS layer/datatype mapping for KLayout DEF->GDS
    lefGdsLayers = {
      li1 = {
        layer = 67;
        datatype = 20;
      };
      mcon = {
        layer = 67;
        datatype = 44;
      };
      met1 = {
        layer = 68;
        datatype = 20;
      };
      via = {
        layer = 68;
        datatype = 44;
      };
      met2 = {
        layer = 69;
        datatype = 20;
      };
      via2 = {
        layer = 69;
        datatype = 44;
      };
      met3 = {
        layer = 70;
        datatype = 20;
      };
      via3 = {
        layer = 70;
        datatype = 44;
      };
      met4 = {
        layer = 71;
        datatype = 20;
      };
      via4 = {
        layer = 71;
        datatype = 44;
      };
      met5 = {
        layer = 72;
        datatype = 20;
      };
    };
  };

  meta = {
    description = "SkyWater Sky130 130nm PDK (ciel open_pdks build)";
    homepage = "https://github.com/fossi-foundation/ciel-releases";
    license = lib.licenses.asl20;
    platforms = lib.platforms.all;
  };
}
