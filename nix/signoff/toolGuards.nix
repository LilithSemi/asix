# Error messages for the precheck program of a fab, decided at eval time. An empty list means the
# fab, the kind and the slot fit the program.
{
  fab,
  isBlock,
  hasTool,
  fabSlot,
}:
let
  runner = fab.precheck.runner or "librelane";
  known = [
    "librelane"
    "tt"
  ];
in
if !hasTool then
  [ ]
else if !builtins.elem runner known then
  [ "mkVerify: precheck.runner of the fab is \"${runner}\". It takes librelane or tt." ]
else if runner == "tt" then
  if isBlock then
    [ ]
  else
    [
      "mkVerify: precheck.runner tt needs a block fab. Use a block fab, or set fabPrecheckTool = false."
    ]
else if fabSlot == null then
  [
    "mkVerify: the fab precheck program needs the slot. Set fabSlot on the tapeout, or fabPrecheckTool = false."
  ]
else
  [ ]
