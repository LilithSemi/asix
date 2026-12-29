# wafer.space shuttle rules, per PDK variant.
{ fetchFromGitHub }:
let
  # The ID cells and the marker come from the wafer.space project template.
  template = fetchFromGitHub {
    owner = "wafer-space";
    repo = "gf180mcu-project-template";
    rev = "d99f6e1ba14e549e80d5d83e113fbd82ed37ed5c";
    hash = "sha256-7LGi38pNIQIttAphp30JOB4rzMzFprH99Tq7UW0Kxm0=";
  };
  idCell =
    {
      name,
      w,
      h,
      anchor,
      x,
      y,
      rotation ? 0,
    }:
    {
      inherit
        name
        w
        h
        anchor
        x
        y
        rotation
        ;
      gds = "${template}/ip/${name}/gds/${name}.gds";
    };
  precheck = fetchFromGitHub {
    owner = "wafer-space";
    repo = "gf180mcu-precheck";
    rev = "9b4e7dab6af073d02b81ecc368069540d2f67db9";
    hash = "sha256-AVX7DEuWLGP1m9duQPsbN+Ih8cFy0EGszh3u63HXxIk=";
  };
in
{
  gf180mcuD = {
    name = "wafer-space";
    pdkVariant = "gf180mcuD";
    # Die slot sizes in um, seal ring included. The origin is the lower left corner.
    slots = {
      "1x1" = {
        w = 3932;
        h = 5122;
      };
      "0p5x1" = {
        w = 1936;
        h = 5122;
      };
      "1x0p5" = {
        w = 3932;
        h = 2531;
      };
      "0p5x0p5" = {
        w = 1936;
        h = 2531;
      };
    };
    # The design draws the seal ring with the PDK PCell. This layer must hold shapes.
    sealRingLayer = {
      layer = 167;
      datatype = 5;
    };
    # Cells that wafer.space fills with the die ID. w and h are the cell size in um.
    # anchor is the die corner, bl for the lower left and tr for the upper right. x and y
    # give the distance in um from that corner to the nearest corner of the placed cell.
    # rotation is counterclockwise in degrees.
    idCells = [
      (idCell {
        name = "gf180mcu_ws_ip__qrcode_id";
        w = 142.8;
        h = 142.8;
        anchor = "bl";
        x = 26;
        y = 26;
      })
      (idCell {
        name = "gf180mcu_ws_ip__shuttle_id";
        w = 195.5;
        h = 59.5;
        anchor = "bl";
        x = 26;
        y = 175.6;
        rotation = 270;
      })
      (idCell {
        name = "gf180mcu_ws_ip__project_id";
        w = 195.5;
        h = 59.5;
        anchor = "bl";
        x = 175.6;
        y = 26;
      })
      (idCell {
        name = "gf180mcu_ws_ip__marker";
        w = 245;
        h = 245;
        anchor = "tr";
        x = 36;
        y = 36;
      })
    ];
    # The precheck program of the fab. It needs an 8 character die ID, and cob adds the checks for
    # the chip on board option (ID cells, pad openings).
    precheck = {
      src = precheck;
      id = "DEADBEEF";
      cob = true;
    };
    # Layers that must have no shapes (5LM only)
    forbiddenLayers = [
      {
        layer = 82;
        datatype = 0;
        name = "Via5";
      }
      {
        layer = 53;
        datatype = 0;
        name = "MetalTop";
      }
    ];
    # From the project template: Metal2 fill ignores Metal1 and Metal3, else a sparse die stays below
    # the 30% Metal2 density. The precheck moves the dummy metal to active metal.
    klayoutFillerOptions.Metal2_ignore_active = true;
    # The precheck reads the dummy poly and metal as the active layers before its checks.
    drcLayerMap =
      map
        (layer: {
          from = {
            inherit layer;
            datatype = 4;
          };
          to = {
            inherit layer;
            datatype = 0;
          };
        })
        [
          30
          34
          36
          42
          46
          81
        ];
    # The precheck flattens the fill cells on read, so Magic sees the dummy poly in the same cell as its COMP fill.
    magicGdsFlatglob = [
      "COMP_FILL"
      "COMP_fill_cell"
      "POLY2_FILL"
      "Poly2_fill_cell"
    ];
    # The wafer.space precheck runs the KLayout deck as "all,-antenna,-density,-cup".
    klayoutDrcExclude = [ "cup" ];
    # The wafer.space precheck runs no LVS and the submission text only recommends signoff checks.
    lvs = {
      required = false;
      tools = [
        "netgen"
        "klayout"
      ];
    };
    dbu = 0.001;
  };
}
