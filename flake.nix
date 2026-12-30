{
  description = "Jugo - Amateur Radio in Ruby, 15 seconds at a time";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  inputs.ft8_lib = {
    url = "github:kgoba/ft8_lib";
    flake = false;
  };

  outputs = { self, nixpkgs, ft8_lib }:
    let
      systems = [ "x86_64-linux" "aarch64-linux" "x86_64-darwin" "aarch64-darwin" ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in {
      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShell {
          packages = [ pkgs.ruby ];
        };
      });
    };
}
