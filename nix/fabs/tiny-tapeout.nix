# Tiny Tapeout tile rules, per PDK variant.
{ fetchFromGitHub }:
let
  # The Tiny Tapeout precheck action takes the main branch of tt-support-tools by default.
  src = fetchFromGitHub {
    owner = "TinyTapeout";
    repo = "tt-support-tools";
    rev = "21568ef7dc774bfadfd3ff6793f36f8437d088b2";
    hash = "sha256-c10jd5Tu0c2djhj0ekmzQ0KdwTYRMF9gCDcjGcTVLw8=";
  };
  # The sizes come from tech/<tech>/tile_sizes.yaml in um. The DEF suffix is def_suffix in tech.py.
  block = tech: suffix: size: w: h: {
    inherit w h;
    def = "${src}/tech/${tech}/def/tt_block_${size}_${suffix}.def";
  };
  gfBlock = block "gf180mcuD" "pgvdd";
  skyBlock = block "sky130A" "pg";
in
{
  gf180mcuD = {
    name = "tiny-tapeout";
    pdkVariant = "gf180mcuD";
    # The fab owns the chip. The design is one block that fills a tile.
    kind = "block";
    blocks = {
      # A micro tile sits in a container project. The container owns Via3 and Metal4, so the tile
      # keeps them empty (micro_forbidden_layers in precheck/tech_data.py). The power pins are on
      # Metal2 or Metal3 (micro_power_pins_layers). The container stripes connect on Metal3, the last one.
      micro = gfBlock "micro" 151.2 66.64 // {
        powerPins = {
          layer = "Metal3";
          minWidthUm = 0.8;
          power = "VPWR";
          ground = "VGND";
        };
        forbiddenLayers = [
          {
            layer = 40;
            datatype = 0;
            name = "Via3";
          }
          {
            layer = 46;
            datatype = 0;
            name = "Metal4";
          }
          {
            layer = 46;
            datatype = 10;
            name = "Metal4_Label";
          }
        ];
      };
      "1x1" = gfBlock "1x1" 346.64 160.72;
      "2x1" = gfBlock "2x1" 711.2 160.72;
      "1x2" = gfBlock "1x2" 346.64 325.36;
      "2x2" = gfBlock "2x2" 711.2 325.36;
      "3x2" = gfBlock "3x2" 1075.76 325.36;
      "3x4" = gfBlock "3x4" 1075.76 736.96;
      "4x2" = gfBlock "4x2" 1440.32 325.36;
      "4x4" = gfBlock "4x4" 1440.32 736.96;
      "4x6" = gfBlock "4x6" 1440.32 1148.56;
      "4x8" = gfBlock "4x8" 1440.32 1560.16;
    };
    # PR_bndry in the PDK layer properties. It must cover the block.
    boundaryLayer = {
      layer = 0;
      datatype = 0;
    };
    # The power pins of the block must be on Metal4 and at least this wide.
    # The net names are VDD_PIN and GND_PIN in project.py.
    powerPins = {
      layer = "Metal4";
      minWidthUm = 0.8;
      power = "VPWR";
      ground = "VGND";
    };
    # Metal5 and Metal5_Label are the forbidden layers in precheck/tech_data.py.
    forbiddenLayers = [
      {
        layer = 81;
        datatype = 0;
        name = "Metal5";
      }
      {
        layer = 81;
        datatype = 10;
        name = "Metal5_Label";
      }
    ];
    topCellPattern = "tt_um_*";
    # The precheck runs the KLayout deck as "all,-density,-antenna". Tiny Tapeout adds fill after the precheck.
    klayoutDrcExclude = [ "density" ];
    # The Tiny Tapeout GDS action runs Netgen LVS and blocks a submission when it fails.
    lvs = {
      required = true;
      tools = [ "netgen" ];
    };
    # The runner "tt" is the precheck of Tiny Tapeout. A precheck without runner is the LibreLane based one.
    precheck = {
      inherit src;
      runner = "tt";
    };
    dbu = 0.001;
  };

  sky130A = {
    name = "tiny-tapeout";
    pdkVariant = "sky130A";
    kind = "block";
    blocks = {
      # A micro tile sits in a container project. The container owns via3 and met4, so the tile keeps
      # them empty (micro_forbidden_layers in precheck/tech_data.py). The power pins are on met2 or
      # met3 (micro_power_pins_layers). The container stripes connect on met3, the last one.
      micro = skyBlock "micro" 70.38 51.68 // {
        powerPins = {
          layer = "met3";
          minWidthUm = 0.8;
          power = "VPWR";
          ground = "VGND";
        };
        forbiddenLayers = [
          {
            layer = 70;
            datatype = 44;
            name = "via3";
          }
          {
            layer = 71;
            datatype = 20;
            name = "met4";
          }
          {
            layer = 71;
            datatype = 16;
            name = "met4_pin";
          }
          {
            layer = 71;
            datatype = 5;
            name = "met4_label";
          }
        ];
      };
      "1x1" = skyBlock "1x1" 161.0 111.52;
      "1x2" = skyBlock "1x2" 161.0 225.76;
      "2x2" = skyBlock "2x2" 334.88 225.76;
      "3x2" = skyBlock "3x2" 508.76 225.76;
      "3x4" = skyBlock "3x4" 508.76 511.36;
      "4x2" = skyBlock "4x2" 682.64 225.76;
      "4x4" = skyBlock "4x4" 682.64 511.36;
      "5x4" = skyBlock "5x4" 856.52 511.36;
      "6x2" = skyBlock "6x2" 1030.4 225.76;
      "6x4" = skyBlock "6x4" 1030.4 511.36;
      "8x2" = skyBlock "8x2" 1378.16 225.76;
      "8x4" = skyBlock "8x4" 1378.16 511.36;
    };
    # prBoundary.boundary in the PDK layer properties. It must cover the block.
    boundaryLayer = {
      layer = 235;
      datatype = 4;
    };
    # power_pins_layer and power_pins_min_width in precheck/tech_data.py. The net names are VDD_PIN and
    # GND_PIN in project.py.
    powerPins = {
      layer = "met4";
      minWidthUm = 1.2;
      power = "VPWR";
      ground = "VGND";
    };
    # met5.drawing, met5.pin and met5.label are the forbidden layers in precheck/tech_data.py.
    forbiddenLayers = [
      {
        layer = 72;
        datatype = 20;
        name = "met5";
      }
      {
        layer = 72;
        datatype = 16;
        name = "met5_pin";
      }
      {
        layer = 72;
        datatype = 5;
        name = "met5_label";
      }
    ];
    topCellPattern = "tt_um_*";
    # The precheck runs the KLayout deck as feol, beol and offgrid. The PDK deck options in
    # klayoutDrcOptions are the same, and no density or antenna rules sit in these groups.
    klayoutDrcExclude = [ ];
    # The Tiny Tapeout GDS action runs the LibreLane flow with Netgen LVS and blocks a submission when it fails.
    lvs = {
      required = true;
      tools = [ "netgen" ];
    };
    precheck = {
      inherit src;
      runner = "tt";
    };
    dbu = 0.001;
  };
}
