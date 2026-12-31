{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs";
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      treefmt-nix,
      ...
    }@inputs:
    let
      inherit (nixpkgs) lib;

      nameValuePair = name: value: { inherit name value; };
      genAttrs = names: f: builtins.listToAttrs (map (n: nameValuePair n (f n)) names);
      allSystems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
        "riscv64-linux"
      ];

      forAllSystems =
        f:
        genAttrs allSystems (
          system:
          f {
            inherit system;
            pkgs = import nixpkgs {
              inherit system;
              overlays = [
                self.overlays.default
              ];
            };
          }
        );

      treefmtEval = forAllSystems ({ pkgs, ... }: treefmt-nix.lib.evalModule pkgs (import ./treefmt.nix));
    in
    {
      overlays.default =
        final: prev:
        (import ./overlays/swig-4_4.nix final prev)
        // {
          gf180mcu-pdk = final.callPackage ./pkgs/gf180mcu-pdk { };
          sky130-pdk = final.callPackage ./pkgs/sky130-pdk { };
          asap7-pdk = final.callPackage ./pkgs/asap7-pdk { };
          asix = final.callPackages ./nix { };
        };

      checks = forAllSystems (
        { system, pkgs, ... }:
        {
          formatting = treefmtEval.${system}.config.build.check self;
          pdk-gf180mcu = pkgs.asix.checkPdk pkgs.gf180mcu-pdk;
          pdk-sky130 = pkgs.asix.checkPdk pkgs.sky130-pdk;
          eval-tapeout = pkgs.callPackage ./nix/tests/eval.nix { };
          drc-detects = pkgs.callPackage ./nix/tests/drc-detects.nix { };
          pnr-reports = pkgs.callPackage ./nix/tests/pnr-reports.nix { };
        }
        // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
          signoff-demo = pkgs.callPackage ./nix/tests/signoff-demo.nix { };
          signoff-demo-broken = pkgs.callPackage ./nix/tests/signoff-demo.nix { broken = true; };
          signoff-demo-broken-logic = pkgs.callPackage ./nix/tests/signoff-demo.nix { logic = true; };
          signoff-demo-nosram-netgen = pkgs.callPackage ./nix/tests/signoff-demo.nix { sram = false; };
          signoff-demo-klayout = pkgs.callPackage ./nix/tests/signoff-demo.nix {
            lvs = "klayout";
            sram = false;
          };
          signoff-demo-klayout-broken-logic = pkgs.callPackage ./nix/tests/signoff-demo.nix {
            lvs = "klayout";
            sram = false;
            logic = true;
          };
          signoff-wafer-space = pkgs.callPackage ./nix/tests/signoff-wafer-space.nix { };
          signoff-wafer-space-broken = pkgs.callPackage ./nix/tests/signoff-wafer-space.nix {
            broken = true;
          };
          signoff-wafer-space-cut = pkgs.callPackage ./nix/tests/signoff-wafer-space.nix {
            cutLink = true;
          };
          signoff-wafer-space-cut-control = pkgs.callPackage ./nix/tests/signoff-wafer-space.nix {
            cutControl = true;
          };
          signoff-wafer-space-pad-link-negatives = pkgs.callPackage ./nix/tests/signoff-wafer-space.nix {
            padLinkNegatives = true;
          };
          tt-block = pkgs.callPackage ./nix/tests/tt-block.nix { pdk = pkgs.gf180mcu-pdk; };
          signoff-tt = pkgs.callPackage ./nix/tests/signoff-tt.nix { pdk = pkgs.gf180mcu-pdk; };
          signoff-tt-negatives = pkgs.callPackage ./nix/tests/signoff-tt.nix {
            pdk = pkgs.gf180mcu-pdk;
            negatives = true;
          };
          tt-block-sky130 = pkgs.callPackage ./nix/tests/tt-block.nix { pdk = pkgs.sky130-pdk; };
          signoff-tt-sky130 = pkgs.callPackage ./nix/tests/signoff-tt.nix { pdk = pkgs.sky130-pdk; };
          signoff-tt-sky130-negatives = pkgs.callPackage ./nix/tests/signoff-tt.nix {
            pdk = pkgs.sky130-pdk;
            negatives = true;
            toolLog = {
              pinLayer = "met4.pin";
              forbidden = "met5.drawing";
            };
          };
          signoff-wafer-space-fab-negatives = pkgs.callPackage ./nix/tests/signoff-wafer-space.nix {
            fabNegatives = true;
          };
        }
      );

      packages = forAllSystems (
        { pkgs, ... }:
        {
          inherit (pkgs)
            asap7-pdk
            gf180mcu-pdk
            sky130-pdk
            ;
        }
      );

      formatter = forAllSystems ({ system, ... }: treefmtEval.${system}.config.build.wrapper);

      legacyPackages = forAllSystems ({ pkgs, ... }: pkgs);
    };
}
