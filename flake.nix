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
      packages = forAllSystems (pkgs: rec {
        ft8 = pkgs.stdenv.mkDerivation {
          pname = "ft8";
          version = "0-unstable";
          src = ft8_lib;

          postPatch = ''
            substituteInPlace common/monitor.c \
              --replace-fail "#define LOG_LEVEL LOG_INFO" "#define LOG_LEVEL LOG_WARN"
          '';

          buildPhase = ''
            runHook preBuild
            $CC -shared -fPIC -O2 -DHAVE_STPCPY -I. -I${./ext} -o libft8.so ft8/*.c common/*.c fft/*.c ${./ext/jugo_decoder.c} ${./ext/jugo_encoder.c} -lm
            runHook postBuild
          '';

          installPhase = ''
            runHook preInstall
            install -Dm755 libft8.so $out/lib/libft8.so
            runHook postInstall
          '';
        };
        default = ft8;
      });

      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShell {
          packages = [ (pkgs.ruby.withPackages (gems: [ gems.rspec gems.pry ])) ]
            ++ pkgs.lib.optionals pkgs.stdenv.hostPlatform.isLinux [ pkgs.alsa-utils ];
          JUGO_FT8_LIB = "${self.packages.${pkgs.stdenv.hostPlatform.system}.ft8}/lib/libft8.so";
          JUGO_FT8_TEST_WAVS = "${ft8_lib}/test/wav";
        };
      });
    };
}
