{
  description = "Development environment for Anx Reader (Flutter + CEF Linux)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, flake-utils }:
    flake-utils.lib.eachSystem [ "x86_64-linux" ] (system:
      let
        pkgs = import nixpkgs {
          inherit system;
          config.allowUnfree = true;
        };

        flutterVersion = pkgs.lib.removeSuffix "\n" (builtins.readFile ./.github/flutter-version);
        gstPlugins = with pkgs.gst_all_1; [
          gstreamer
          gst-plugins-base
          gst-plugins-good
          gst-plugins-bad
          gst-plugins-ugly
          gst-libav
        ];

        runtimeLibs = (with pkgs; [
          gtk3
          glib
          libepoxy
          pcre2
          libsecret
          sqlite

          libunwind

          nss
          nspr
          alsa-lib
          cups
          dbus
          expat
          libdrm
          mesa
          libgbm
          libGL
          vulkan-loader
          pango
          cairo
          atk
          at-spi2-atk
          at-spi2-core
          libxkbcommon
          udev
          systemd
          zlib

          libX11
          libXcomposite
          libXdamage
          libXext
          libXfixes
          libXrandr
          libxcb
          libXcursor
          libXi
          libXrender
          libXtst
          wayland
        ]) ++ gstPlugins;

        # Unlike mkShell, an FHS environment doesn't add the propagated
        # development outputs of GTK/GStreamer/Libsecret automatically.
        # Keep their declared pkg-config dependency chain available.
        dependencyNode = package: {
          key = package.outPath;
          inherit package;
        };
        developmentLibs = map (entry: entry.package) (builtins.genericClosure {
          startSet = map dependencyNode [
            pkgs.gtk3
            pkgs.gst_all_1.gstreamer
            pkgs.gst_all_1.gst-plugins-base
            pkgs.libsecret
          ];
          operator = entry: map dependencyNode (builtins.filter pkgs.lib.isDerivation
            (entry.package.propagatedBuildInputs or [ ]));
        });
      in
      {
        # The upstream Flutter SDK contains ordinary Linux ELF binaries. Use
        # an FHS environment rather than silently installing a different
        # Flutter release from nixpkgs.
        devShells.default = (pkgs.buildFHSEnv {
          name = "anx-reader-dev";
          # Flutter/CMake need headers and pkg-config files as well as runtime libs.
          extraOutputsToInstall = [ "dev" ];
          targetPkgs = pkgs: (with pkgs; [
            cmake
            ninja
            pkg-config
            llvmPackages_19.clang
            llvmPackages_19.bintools
            git
            curl
            wget
            fuse
            gnumake
            unzip
            xz
            patchelf
            xclip
            jq
            which
          ]) ++ runtimeLibs ++ developmentLibs;
          runScript = "bash";
          profile = ''
            export GST_PLUGIN_SYSTEM_PATH_1_0="${pkgs.lib.makeSearchPathOutput "lib" "lib/gstreamer-1.0" gstPlugins}"
            export PKG_CONFIG_PATH="/usr/share/pkgconfig:$PKG_CONFIG_PATH"
            export CC="${pkgs.llvmPackages_19.clang}/bin/clang"
            export CXX="${pkgs.llvmPackages_19.clang}/bin/clang++"

            if [ -n "''${ANX_FLUTTER_SDK:-}" ]; then
              if [ ! -x "$ANX_FLUTTER_SDK/bin/flutter" ]; then
                echo "ANX_FLUTTER_SDK does not point to a Flutter SDK." >&2
                exit 1
              fi
              export PATH="$ANX_FLUTTER_SDK/bin:$PATH"
            fi
            ${pkgs.bash}/bin/bash ${./scripts/nix/check-flutter.sh} ${flutterVersion} || exit 1
          '';
        }).env;
      }
    );
}
