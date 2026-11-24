{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  cellLib ? "gf180mcu_fd_sc_mcu7t5v0",
  siteName ? "GF018hv5v_mcu_sc7",
  libCorner ? "tt_025C_3v30",
  variant ? "gf180mcuD",
}:

let
  pdk-src = fetchFromGitHub {
    owner = "wafer-space";
    repo = "gf180mcu";
    rev = "1.8.0";
    hash = "sha256-+LYKskX0Ym2c9SmZOyiTZblAu1OL0CmM8pBGBVhI7MM=";
  };
in
stdenvNoCC.mkDerivation {
  pname = "gf180mcu-pdk";
  version = "1.8.0";

  dontUnpack = true;
  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out/share/pdk
    cp -r ${pdk-src}/${variant} $out/share/pdk/${variant}
    chmod -R u+w $out/share/pdk/${variant}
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
    sramLib = "gf180mcu_fd_ip_sram";
    drcVariant = lib.removePrefix "gf180mcu" variant;
    # Options for the gf180mcu.drc deck. gf180mcuD has 5 metal layers and an 11K top metal option.
    klayoutDrcOptions = {
      feol = "true";
      beol = "true";
      offgrid = "true";
      conn_drc = "true";
      wedge = "true";
      run_mode = "deep";
      metal_top = "11K";
      metal_level = "5LM";
      mim_option = "B";
    };
    # klayoutDrc is a runner with the run_drc.py CLI: --path --topcell --variant --run_dir --table.
    tech = {
      magicrc = "libs.tech/magic/${variant}.magicrc";
      netgenSetup = "libs.tech/netgen/${variant}_setup.tcl";
      klayoutDrc = "libs.tech/klayout/tech/drc/run_drc.py";
      klayoutDrcDeck = "libs.tech/klayout/tech/drc/gf180mcu.drc";
      klayoutLvs = "libs.tech/klayout/tech/lvs/run_lvs.py";
    };
    # Per-layer routing capacity adjustments (0.0 = full, 1.0 = blocked)
    tileLayerAdjustments = { };
    topLayerAdjustments = { };
    commentLayer = {
      layer = 236;
      datatype = 0;
    };
    # DRC rule tables relevant to our design (skip analog/specialty decks)
    drcTables = [
      "metal1"
      "metal2"
      "metal3"
      "metal4"
      "metal5"
      "metaltop"
      "via1"
      "via2"
      "via3"
      "via4"
      "contact"
      "geom"
    ];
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
    description = "GlobalFoundries GF180MCU 180nm PDK (wafer.space open_pdks build)";
    homepage = "https://github.com/wafer-space/gf180mcu";
    license = lib.licenses.asl20;
    platforms = lib.platforms.all;
  };
}
