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
  # The sizes come from tech/gf180mcuD/tile_sizes.yaml in um.
  block = size: w: h: {
    inherit w h;
    def = "${src}/tech/gf180mcuD/def/tt_block_${size}_pgvdd.def";
  };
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
      micro = block "micro" 151.2 66.64 // {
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
      "1x1" = block "1x1" 346.64 160.72;
      "2x1" = block "2x1" 711.2 160.72;
      "1x2" = block "1x2" 346.64 325.36;
      "2x2" = block "2x2" 711.2 325.36;
      "3x2" = block "3x2" 1075.76 325.36;
      "3x4" = block "3x4" 1075.76 736.96;
      "4x2" = block "4x2" 1440.32 325.36;
      "4x4" = block "4x4" 1440.32 736.96;
      "4x6" = block "4x6" 1440.32 1148.56;
      "4x8" = block "4x8" 1440.32 1560.16;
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
}
