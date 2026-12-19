{
  description = "KStore – wielodystrybucyjny sklep z aplikacjami (backend Go + Quickshell)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs = { self, nixpkgs }:
    let
      supportedSystems = [ "x86_64-linux" "aarch64-linux" ];
      forAllSystems = nixpkgs.lib.genAttrs supportedSystems;
    in {
      packages = forAllSystems (system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          version = "7.4.0";

          kstore-backend = pkgs.buildGoModule {
            pname = "kstore-backend";
            inherit version;
            src = ./backend;
            vendorHash = null;
            env.CGO_ENABLED = "0";
            ldflags = [ "-s" "-w" ];
            doCheck = true;
          };

          kstore = pkgs.stdenvNoCC.mkDerivation {
            pname = "kstore";
            inherit version;
            src = self;

            nativeBuildInputs = [ pkgs.makeWrapper ];

            dontBuild = true;

            installPhase = ''
              runHook preInstall
              install -d $out/share/kstore $out/bin
              install -m644 *.qml $out/share/kstore/
              install -m755 \
                ${kstore-backend}/bin/kstore-backend \
                kstore.sh run-appimage.sh deb-install.sh askpass.sh iconfile.sh \
                $out/share/kstore/
              install -Dm644 packaging/kstore.desktop $out/share/applications/kstore.desktop
              install -Dm644 packaging/kstore.svg $out/share/icons/hicolor/scalable/apps/kstore.svg
              install -Dm644 README.md $out/share/doc/kstore/README.md
              install -Dm644 LICENSE $out/share/licenses/kstore/LICENSE

              makeWrapper $out/share/kstore/kstore.sh $out/bin/kstore \
                --prefix PATH : ${pkgs.lib.makeBinPath [
                  pkgs.quickshell
                  pkgs.coreutils
                  pkgs.gnugrep
                  pkgs.gnused
                  pkgs.procps
                  pkgs.libarchive
                  pkgs.libnotify
                  pkgs.glib
                  pkgs.desktop-file-utils
                  pkgs.xdg-utils
                  pkgs.curl
                ]}
              runHook postInstall
            '';

            meta = with pkgs.lib; {
              description = "Multi-distro application store built with Quickshell and a pure-Go backend";
              homepage = "https://github.com/RedPands2221/kstore";
              license = licenses.mit;
              platforms = platforms.linux;
              mainProgram = "kstore";
            };
          };
        in {
          inherit kstore kstore-backend;
          default = kstore;
        }
      );

      apps = forAllSystems (system: {
        default = {
          type = "app";
          program = "${self.packages.${system}.default}/bin/kstore";
        };
      });

      devShells = forAllSystems (system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in {
          default = pkgs.mkShell {
            packages = [ pkgs.go pkgs.quickshell pkgs.qt6.qtdeclarative pkgs.libarchive pkgs.libnotify ];
          };
        }
      );
    };
}
