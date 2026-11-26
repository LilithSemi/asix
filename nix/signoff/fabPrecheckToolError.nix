# The error message when the fab precheck program is asked for a fab kind it does not support, or null.
{ fabKind, fabPrecheckTool }:
if fabPrecheckTool && fabKind == "block" then
  "mkVerify: the fab precheck program does not support the ${fabKind} fab kind yet. Set fabPrecheckTool = false."
else
  null
