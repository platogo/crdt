{
  description = "CRDT - composable conflict-free replicated data types in Elixir";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, flake-utils }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = nixpkgs.legacyPackages.${system};
      in
      {
        devShells.default = pkgs.mkShell {
          # newest Elixir available in nixpkgs
          buildInputs = [
            pkgs.beamPackages.elixir_1_20
            pkgs.beamPackages.erlang
          ];
        };
      }
    );
}
