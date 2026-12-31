# ASAP7 predictive 7 nm PDK: the 7.5 track RVT cells with the NLDM liberty of three corners.
# No fab takes ASAP7, so mkTapeout and mkVerify do not use it.
{
  lib,
  stdenvNoCC,
  fetchurl,
  p7zip,
  writeText,
}:
let
  rev = "97f13d43256d3c43e76688d90e6d4f708669351c";
  file =
    path: hash:
    fetchurl {
      url = "https://raw.githubusercontent.com/The-OpenROAD-Project/asap7sc7p5t_28/${rev}/${path}";
      inherit hash;
    };

  cellLib = "asap7sc7p5t_28_R";
  siteName = "asap7sc7p5t";
  techLef = file "techlef_misc/asap7_tech_1x_201209.lef" "sha256-dM8kdAMQAoCdGJGoulaKLjZyIQP5ItaAYx5RBDTNVTY=";
  cellLef = file "LEF/asap7sc7p5t_28_R_1x_220121a.lef" "sha256-9vagbCRWUyGaPbIZjv0v0fou4/6PWe+8i8+SWq1Pv9k=";

  corners = {
    TT = {
      voltage = 0.7;
      temperature = 25;
    };
    SS = {
      voltage = 0.63;
      temperature = 100;
    };
    FF = {
      voltage = 0.77;
      temperature = 0;
    };
  };

  # The newest release of each cell group and corner.
  libs = {
    TT = {
      ADDED_RVT_TT_nldm_261116 = "sha256-kSqV7yCP/NKCQTRXUOg216zCby+GLiJMtfRBoZVtcHc=";
      AO_RVT_TT_nldm_211120 = "sha256-2OwsmPBwmBfPm/CKxr0zY7oIZ4m9vrnRA2s+Wy6lYEE=";
      INVBUF_RVT_TT_nldm_220122 = "sha256-OAO7kDgLw5RF2xfS9gosU71Lr2Pd/7x0KreuZR3GSeA=";
      OA_RVT_TT_nldm_211120 = "sha256-alIE+X/8JC6Zm6/t9d6V3AakliSSj5jbt7QVyeSS5ok=";
      SEQ_RVT_TT_nldm_220123 = "sha256-4olbOwsy5NCqEOBMRltil+7FqOs2FQWO3IWV+usJQTg=";
      SIMPLE_RVT_TT_nldm_211120 = "sha256-eMXlXsI57+CARYUy+fVd/1RXw85BRNjJ8rrBpIS2NMQ=";
      TBUF_RVT_TT_nldm_260831 = "sha256-I7Wn1zVq3790oeQwg4keLMO7j2CfL7UCy5OMIlRkzPU=";
    };
    SS = {
      ADDED_RVT_SS_nldm_261116 = "sha256-FCL3T4sdV3q25A1eu0bG5eZIVpxO4ZRLiaNKpT1BkaU=";
      AO_RVT_SS_nldm_211120 = "sha256-58eKLPl+E6566yLVLpzbT7PD8cfUA0ohPbcLANU0/tI=";
      INVBUF_RVT_SS_nldm_220122 = "sha256-2faXjvPjtSonzQMb225ptI0J71rCVSIjEIBUzAVwJVQ=";
      OA_RVT_SS_nldm_211120 = "sha256-j6DWnvJTICUj6GiQpiJgEKBj/GpxonSSaOfc2/SPX/U=";
      SEQ_RVT_SS_nldm_220123 = "sha256-daW2TjO6sIp+KCWN4Q47hm8vJ8bvPpyRZQl2kNR9A2I=";
      SIMPLE_RVT_SS_nldm_211120 = "sha256-HZRILI8CPrJ8rje5wrQbOQdQ58IB15yF/6Mm31Ax0pM=";
      TBUF_RVT_SS_nldm_260831 = "sha256-stJ5OYo9+24YN3euEMrv3g4r4mN6oqJjH1RPmf+Yhpo=";
    };
    FF = {
      ADDED_RVT_FF_nldm_261116 = "sha256-FMhYewj5boRq16bIV/Ld3Rs8obJuHWqxv1CPmsgKsUE=";
      AO_RVT_FF_nldm_211120 = "sha256-LpWkyoATjmm/JyiEibJEcrwNZDG0v2XAam1xkl7IozY=";
      INVBUF_RVT_FF_nldm_220122 = "sha256-HZxKiRYz9dGXZZ45hkp045+b0wRlWJFoSR44SI++o4Y=";
      OA_RVT_FF_nldm_211120 = "sha256-A48VmYqReYpncevzQiqM6WanZv+imkHzCVa+lfiP9yA=";
      SEQ_RVT_FF_nldm_220123 = "sha256-NfljsAKJIbx6YiR4Xu9B9frs6tynYtZDI2mvO+ewY5E=";
      SIMPLE_RVT_FF_nldm_250407 = "sha256-SkyFf5Gw+7XvyWFYyDd6oc3EDts4eJmw3+l/+521Gfw=";
      TBUF_RVT_FF_nldm_260831 = "sha256-MpcaBjHZ3Hj2Q+hA3sXyVBtw7ZjrdqSxudU9ct+J4Wg=";
    };
  };
  libSrcs = lib.mapAttrs (_: lib.mapAttrs (n: file "LIB/NLDM/asap7sc7p5t_${n}.lib.7z")) libs;

  root = "share/pdk/asap7";
  libFiles = lib.mapAttrs (c: l: map (n: "lib/${c}/asap7sc7p5t_${n}.lib") (lib.attrNames l)) libs;
  manifest = writeText "asap7.json" (
    builtins.toJSON {
      inherit cellLib siteName;
      techLef = "lef/asap7_tech_1x_201209.lef";
      cellLef = "lef/asap7sc7p5t_28_R_1x_220121a.lef";
      corners = lib.mapAttrs (c: v: v // { libs = libFiles.${c}; }) corners;
    }
  );
in
stdenvNoCC.mkDerivation {
  pname = "asap7-pdk";
  version = "0-unstable-2026-11-24";

  dontUnpack = true;
  dontConfigure = true;
  dontBuild = true;
  nativeBuildInputs = [ p7zip ];

  installPhase = ''
    runHook preInstall
    mkdir -p $out/${root}/lef
    cp ${techLef} $out/${root}/lef/asap7_tech_1x_201209.lef
    cp ${cellLef} $out/${root}/lef/asap7sc7p5t_28_R_1x_220121a.lef
    ${lib.concatStrings (
      lib.mapAttrsToList (c: srcs: ''
        mkdir -p $out/${root}/lib/${c}
        ${lib.concatMapStrings (s: "7z x -y -o$out/${root}/lib/${c} ${s} > /dev/null\n") (
          lib.attrValues srcs
        )}
      '') libSrcs
    )}
    cp ${manifest} $out/${root}/asap7.json
    runHook postInstall
  '';

  # Each liberty must match the corner voltage, and each liberty cell must have a LEF macro.
  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    cd $out/${root}
    grep -o '^MACRO [A-Za-z0-9_]*' lef/asap7sc7p5t_28_R_1x_220121a.lef | cut -d' ' -f2 | sort -u > $TMPDIR/macros
    ${lib.concatStrings (
      lib.mapAttrsToList (c: v: ''
        for f in ${lib.concatStringsSep " " libFiles.${c}}; do
          test -s $f
          grep -Eq 'voltage_map \(VDD, ${builtins.toJSON v.voltage}\)' $f || { echo "$f: VDD is not ${builtins.toJSON v.voltage}"; exit 1; }
          sed -n 's/^ *cell *( *\([A-Za-z0-9_]*\).*/\1/p' $f | sort -u | comm -23 - $TMPDIR/macros > $TMPDIR/missing
          if [ -s $TMPDIR/missing ]; then echo "$f: cells with no LEF macro:"; cat $TMPDIR/missing; exit 1; fi
        done
      '') corners
    )}
    runHook postInstallCheck
  '';

  passthru = {
    inherit
      cellLib
      siteName
      corners
      root
      ;
  };

  meta = {
    description = "ASAP7 predictive 7 nm PDK, 7.5 track RVT standard cells";
    homepage = "https://github.com/The-OpenROAD-Project/asap7sc7p5t_28";
    license = lib.licenses.bsd3;
    platforms = lib.platforms.all;
  };
}
