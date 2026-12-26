{
  description = "Development environment for Anx Reader (Flutter + CEF Linux)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, flake-utils }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = import nixpkgs {
          inherit system;
          config.allowUnfree = true;
        };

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
      in
      {
        devShells.default = pkgs.mkShell.override {
          stdenv = pkgs.llvmPackages_19.stdenv;
        } {
          nativeBuildInputs = with pkgs; [
            flutter
            cmake
            ninja
            pkg-config
            llvmPackages_19.clang
            llvmPackages_19.bintools
            git
            curl
            unzip
            xz
            patchelf
            xclip
          ];

          buildInputs = runtimeLibs;

          hardeningDisable = [ "fortify" "fortify3" ];

          LD_LIBRARY_PATH = pkgs.lib.makeLibraryPath runtimeLibs;

          GST_PLUGIN_SYSTEM_PATH_1_0 =
            pkgs.lib.makeSearchPathOutput "lib" "lib/gstreamer-1.0" gstPlugins;

          CC = "${pkgs.llvmPackages_19.clang}/bin/clang";
          CXX = "${pkgs.llvmPackages_19.clang}/bin/clang++";

          shellHook = ''
            export CHROME_EXECUTABLE="$(which chromium 2>/dev/null || true)"
            echo "Anx Reader Linux DevShell ready."
            echo "Clang: $(clang --version | head -n 1)"
            echo "Flutter: $(flutter --version | head -n 1)"
          '';
        };
      }
    );
}