{
  description = "Convi";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    flake-utils.url = "github:numtide/flake-utils";
    flakebox.inputs.nixpkgs.follows = "nixpkgs";
    flakebox.url = "github:rustshop/flakebox";
  };

  outputs =
    {
      self,
      nixpkgs,
      flake-utils,
      flakebox,
    }:
    flake-utils.lib.eachDefaultSystem (
      system:
      let
        pkgs = nixpkgs.legacyPackages.${system};
        projectName = "convi";

        flakeboxLib = flakebox.lib.mkLib pkgs {
          config = {
            github.ci.enable = false;
            just.rules.watch.enable = false;
            vale.enable = true;
            toolchain.components = [
              "rustc"
              "cargo"
              "clippy"
              "rust-analyzer"
              "rust-src"
              "rustfmt"
            ];
          };
        };

        # needs to include all source files relevant for building
        buildPaths = [
          "Cargo.toml"
          "Cargo.lock"
          "src"
          "tests"
          "README.md"
        ];

        buildSrc = flakeboxLib.source.fromPaths {
          root = ./.;
          paths = buildPaths;
        };

        bareMetal = "thumbv6m-none-eabi";
        targets = {
          inherit (flakeboxLib.mkStdTargets { }) default;
          thumb = _: {
            args = { };
            componentTargets = [ bareMetal ];
          };
        };
        multiBuild =
          (flakeboxLib.craneMultiBuild {
            toolchains.default = flakeboxLib.mkFenixToolchain { inherit targets; };
          })
            (
              craneLib':
              let
                craneLib = craneLib'.overrideArgs {
                  pname = projectName;
                  src = buildSrc;
                  nativeBuildInputs = [ ];
                  env.RUSTDOCFLAGS = "-D warnings";
                };
              in
              rec {
                # CI targets - accessible as .#ci.* via legacyPackages
                workspaceDeps = craneLib.buildWorkspaceDepsOnly { };

                workspace = craneLib.buildWorkspace {
                  cargoArtifacts = workspaceDeps;
                };

                # Terminal gates do not need reusable target archives.
                tests = craneLib.cargoNextest {
                  cargoArtifacts = workspace;
                  cargoNextestExtraArgs = "--workspace";
                  doInstallCargoArtifacts = false;
                };

                noStd = craneLib.mkCargoDerivation {
                  pname = "convi-no-std";
                  cargoArtifacts = workspaceDeps;
                  buildPhaseCargoCommand = ''
                    cargoWithProfile check --locked --lib --target ${bareMetal}
                    cargoWithProfile check --locked --lib --target ${bareMetal} --features min_target_pointer_width_32
                  '';
                  doInstallCargoArtifacts = false;
                };

                clippy = craneLib.cargoClippy {
                  cargoArtifacts = workspaceDeps;
                  doInstallCargoArtifacts = false;
                };

                cargoFmt = craneLib.cargoFmt {
                  cargoArtifacts = null;
                  doInstallCargoArtifacts = false;
                };

                # Main package
                ${projectName} = craneLib.buildPackage {
                  cargoArtifacts = workspaceDeps;
                };
              }
            );

        # Standalone treefmt check (covers Rust + Nix + TOML formatting)
        treefmt =
          pkgs.runCommand "treefmt-check"
            {
              nativeBuildInputs = [
                pkgs.treefmt
                pkgs.nixfmt
                pkgs.rustfmt
                pkgs.taplo
              ];
              src = self;
            }
            ''
              cp -r $src work && chmod -R u+w work
              cd work
              treefmt --ci
              touch $out
            '';
      in
      {
        packages = {
          treefmt = treefmt;
          default = multiBuild.${projectName};
        };
        legacyPackages = multiBuild;

        devShells = flakeboxLib.mkShells {
          inherit targets;
          packages = [ pkgs.taplo ];
        };
      }
    );
}
