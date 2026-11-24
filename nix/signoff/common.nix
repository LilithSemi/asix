# Shell snippets shared by signoff check nodes.
{ klayout }:
{
  klayoutEnv = ''
    export PYTHONPATH="${klayout}/lib/pymod''${PYTHONPATH:+:$PYTHONPATH}"
    export QT_QPA_PLATFORM=offscreen
  '';
}
