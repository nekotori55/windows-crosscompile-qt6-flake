#
# A lot of things were learned from
# https://github.com/logos-co/logos-nix/blob/7c1eb8bc390546f32aaf134866a1c7db8e9311cc/nix/windows/cross-overlay.nix
# Thanks
#
final: prev:
let
  lib = prev.lib;
in
{
  # mingw patches only apply to Python 3.11 currently
  # https://github.com/NixOS/nixpkgs/blob/a7617305aa36e65ec1983616d580da039dd02ca5/pkgs/development/interpreters/python/cpython/default.nix#L888
  python3 = final.python311;
  python3Packages = final.python311Packages;

  # https://github.com/NixOS/nixpkgs/issues/156343
  # https://github.com/NixOS/nixpkgs/issues/156343#issuecomment-1019557774
  stdenv = prev.stdenv.override {
    cc = prev.stdenv.cc.override {
      extraBuildCommands = ''
        printf '%s' ' -L${final.windows.mcfgthreads}/lib' \
          >> $out/nix-support/cc-ldflags

        printf '%s' ' -I${final.windows.mcfgthreads.dev}/include' \
          >> $out/nix-support/cc-cflags
      '';
    };
  };

  # Causes build failure but not used so disabled
  # https://github.com/logos-co/logos-nix/blob/7c1eb8bc390546f32aaf134866a1c7db8e9311cc/nix/windows/cross-overlay.nix#L264
  libwebp = prev.libwebp.overrideAttrs (old: {
    cmakeFlags = (old.cmakeFlags or [ ]) ++ [
      (lib.cmakeBool "WEBP_BUILD_CWEBP" false)
      (lib.cmakeBool "WEBP_BUILD_DWEBP" false)
      (lib.cmakeBool "WEBP_BUILD_GIF2WEBP" false)
      (lib.cmakeBool "WEBP_BUILD_IMG2WEBP" false)
      (lib.cmakeBool "WEBP_BUILD_VWEBP" false)
      (lib.cmakeBool "WEBP_BUILD_WEBPINFO" false)
      (lib.cmakeBool "WEBP_BUILD_WEBPMUX" false)
    ];
  });

  # Current patch in upstream does not work for mingw build of upstream giflib version
  # TODO: send PR to upstream with the new patch
  giflib = prev.giflib.overrideAttrs (old: {
    patches =
      builtins.filter (p: !(prev.lib.hasInfix "001-mingw-build.patch" (toString p))) old.patches
      ++ [ ./giflib-mingw.patch ];
  });

  qt6 = prev.qt6.overrideScope (
    qfinal: qprev: {
      qtModule =
        args:
        qprev.qtModule (
          args
          // {
            meta = (args.meta or { }) // {
              platforms = lib.platforms.unix ++ lib.platforms.windows;
            };
          }
        );

      # Exclude libglvnd from build (causes build failure)
      # https://github.com/NixOS/nixpkgs/issues/401503
      qtbase =
        let
          exclude-list = [
            "libglvnd"
          ];
          filterfunc = pkg: !(builtins.elem (pkg.pname or "") exclude-list);
        in
        qprev.qtbase.overrideAttrs (old: {
          buildInputs = builtins.filter filterfunc (old.buildInputs or [ ]);
          propagatedBuildInputs = builtins.filter filterfunc (old.propagatedBuildInputs or [ ]);
        });

      qtdeclarative = qprev.qtdeclarative.overrideAttrs (old: {
        cmakeFlags = (old.cmakeFlags or [ ]) ++ [
          "-DQt6QmlTools_DIR=${final.pkgsBuildBuild.qt6.qtdeclarative}/lib/cmake/Qt6QmlTools"
          "-DQt6QuickTools_DIR=${final.pkgsBuildBuild.qt6.qtdeclarative}/lib/cmake/Qt6QuickTools"
          "-DQt6ShaderToolsTools_DIR=${final.pkgsBuildBuild.qt6.qtshadertools}/lib/cmake/Qt6ShaderToolsTools"
        ];
      });
    }
  );
}
