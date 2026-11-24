# wafer.space shuttle rules, per PDK variant.
{
  gf180mcuD = {
    name = "wafer-space";
    pdkVariant = "gf180mcuD";
    # Die slot sizes in um, seal ring included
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
    sealRing = {
      layer = 167;
      datatype = 5;
      width = 26;
    };
    idCell = "gf180mcu_ws_ip__id";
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
    dbu = 0.001;
  };
}
