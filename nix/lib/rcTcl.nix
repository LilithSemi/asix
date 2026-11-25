# Text of a Tcl file with the PDK wire RC values. Returns null when the PDK has none.
{ lib }:
pdk:
let
  layersRc = pdk.layersRc or null;
  viasR = pdk.viasR or null;
  wireRcLayers = pdk.wireRcLayers or null;
  # set_wire_rc takes -layer for one layer and -layers for a list.
  wireArgs =
    kind: layers:
    "set_wire_rc -${kind} ${
      if lib.length layers == 1 then "-layer ${lib.head layers}" else ''-layers "${toString layers}"''
    }";
  lines =
    lib.optionals (layersRc != null) (
      lib.mapAttrsToList (
        layer: v: "set_layer_rc -layer ${layer} -resistance ${v.res} -capacitance ${v.cap}"
      ) layersRc
    )
    ++ lib.optionals (viasR != null) (
      lib.mapAttrsToList (via: r: "set_layer_rc -via ${via} -resistance ${r}") viasR
    )
    ++ lib.optionals (wireRcLayers != null) [
      (wireArgs "signal" wireRcLayers.signal)
      (wireArgs "clock" wireRcLayers.clock)
    ];
in
if lines == [ ] then null else lib.concatStringsSep "\n" lines + "\n"
