{
  description = "Reproducible Chi web app with gomod2nix and tests";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
    gomod2nix.url = "github:nix-community/gomod2nix";
  };

  outputs = { self, nixpkgs, flake-utils, gomod2nix }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        goVersion = "go_1_25";

        pkgs = import nixpkgs {
          inherit system;
          overlays = [
            gomod2nix.overlays.default
            (final: prev: {
              go = prev.${goVersion};
            })
          ];
        };

        go = pkgs.${goVersion};
        gopls = pkgs.gopls;
        gotools = pkgs.gotools;
        golangci-lint = pkgs.golangci-lint;
        delve = pkgs.delve;
        air = pkgs.air;
        gomod2nix-pkg = pkgs.gomod2nix;
      in {
        packages.default = pkgs.buildGoApplication {
          pname = "chi-app";
          version = "0.1.0";
          src = ./.;
          modules = ./gomod2nix.toml;
          CGO_ENABLED = 0;
          ldflags = [ "-s" "-w" ];

          meta = with pkgs.lib; {
            description = "A simple Chi web application built with Nix";
            homepage = "https://github.com/yourusername/nix-go";
            license = licenses.mit;
            maintainers = [];
            platforms = platforms.linux ++ platforms.darwin;
          };
        };

        packages.docker = pkgs.dockerTools.buildLayeredImage {
          name = "chi-app";
          tag = "latest";
          contents = [ self.packages.${system}.default ];
          config = {
            Cmd = [ "${self.packages.${system}.default}/bin/chi-app" ];
            ExposedPorts = {
              "8080/tcp" = {};
            };
            Env = [
              "ADDR=:8080"
            ];
          };
        };

        devShells.default = pkgs.mkShell {
          buildInputs = [
            go
            gopls
            gotools
            golangci-lint
            delve
            air
            gomod2nix-pkg
          ];

          shellHook = ''
            export CGO_CFLAGS="-U_FORTIFY_SOURCE"
            
            echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
            echo "Go development environment"
            echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
            echo "Go version:          $(${go}/bin/go version | grep -oP 'go\K[0-9.]+')"
            echo "gopls version:       $(${gopls}/bin/gopls version | grep -oP 'v[0-9.]+')"
            echo "golangci-lint:       $(${golangci-lint}/bin/golangci-lint version 2>&1 | head -1 | grep -oP 'version \K[0-9.]+')"
            echo "delve installed:     ✓"
            echo "air installed:       ✓"
            echo "gomod2nix installed: ✓"
            echo ""
            echo "Available commands:"
            echo "  go run .              - Run the application"
            echo "  go test ./... -v      - Run tests"
            echo "  golangci-lint run     - Run linter"
            echo "  air                   - Run with live reload"
            echo "  dlv debug             - Debug with delve"
            echo "  gomod2nix generate    - Update dependencies"
            echo "  nix build             - Build the binary"
            echo "  nix flake check       - Run all checks"
            echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
          '';
        };

        checks = {
          # Test check
          test = pkgs.buildGoApplication {
            pname = "chi-app-tests";
            version = "0.1.0";
            src = ./.;
            modules = ./gomod2nix.toml;
            checkPhase = ''
              runHook preCheck
              go test ./... -v -cover
              runHook postCheck
            '';
            doCheck = true;
            installPhase = ''
              mkdir -p $out
              echo "Tests passed" > $out/test-results.txt
            '';
          };

          # Format check
          format = pkgs.runCommand "chi-app-format" {
            buildInputs = [ go ];
          } ''
            cp -r ${./.} src
            cd src
            chmod -R +w .
            if [ -n "$(gofmt -l .)" ]; then
              echo "The following files are not formatted:"
              gofmt -l .
              exit 1
            fi
            touch $out
          '';

          # Note: Linting is available via `golangci-lint run` in the dev shell
          # Running it as a Nix check is complex due to gomod2nix's module cache management
        };
      });
}
