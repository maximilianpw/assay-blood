{
  description = "Proves that a build works on a real, throwaway stage, and remembers how far it got";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/1e69be93f90631933f1b6cb823bc985c152d2575";
    # nixpkgs' Blood recipe alone: Blood 0.0.19, which this nixpkgs does not have.
    blood-recipe = {
      url = "file+https://raw.githubusercontent.com/NixOS/nixpkgs/0d10570cb71a5014b4d9904f4c6c20c0546b6bad/pkgs/by-name/bl/blood/package.nix";
      flake = false;
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      blood-recipe,
    }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      blood = pkgs.callPackage blood-recipe.outPath { };
      shakedown = pkgs.callPackage ./nix/package.nix { inherit blood; };
    in
    {
      packages.${system} = {
        default = shakedown;
        inherit shakedown;
      };

      devShells.${system}.default = pkgs.mkShell { packages = [ blood ]; };

      # Building it runs the tests, the crash test and the example.
      checks.${system}.shakedown = shakedown;
    };
}
