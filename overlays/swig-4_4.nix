final: prev:
let
  # SWIG 4.5 no longer defines the PyInt_* and PyString_* names that or-tools and OpenROAD use.
  # Remove when nixpkgs fixes this.
  swig = prev.swig.overrideAttrs (old: rec {
    version = "4.4.1";
    src = prev.fetchFromGitHub {
      owner = "swig";
      repo = "swig";
      tag = "v${version}";
      hash = "sha256-jsi83v9sg0n5kUfDACqdNAS2VuLSyxv+pe2LRcO4Khc=";
    };
  });
in
{
  or-tools = prev.or-tools.override { inherit swig; };
  openroad = prev.openroad.override {
    inherit swig;
    inherit (final) or-tools;
  };
}
