# Result of the LVS rule of a fab, decided at eval time. A fab without lvs data needs no LVS.
{ fab, lvs }:
let
  rule =
    fab.lvs or {
      required = false;
      tools = [ ];
    };
  tool = if lvs == null then "off" else lvs;
  need = builtins.concatStringsSep " or " rule.tools;
in
if rule.required && lvs != null && builtins.elem lvs rule.tools then
  {
    ok = true;
    line = "LVS with ${lvs} as required by ${fab.name}";
  }
else if rule.required then
  {
    ok = false;
    line = "${fab.name} requires LVS with ${need}, mkVerify lvs is ${tool}";
  }
else
  {
    ok = true;
    line = "LVS not required by ${fab.name}, mkVerify lvs is ${tool}";
  }
