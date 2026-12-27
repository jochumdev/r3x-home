inputs: {

  # r3x framework input. In impure/--file mode (just recipes) use the live
  # sibling checkout ../r3x; in pure flake mode (.# refs) use the npins pin.
  # After committing r3x, run `npins update r3x` here to refresh the pin.
  r3x = source: if builtins ? currentSystem then { outPath = ../r3x; } else source;

  nixpkgs =
    source:
    source
    // builtins.fetchTree {
      type = "tarball";
      url = source.url;
      narHash = source.hash;
    };

  flake-parts.inputs.nixpkgs-lib.follows = "nixpkgs";
  helium.inputs.utils.follows = "flake-utils";

  # Shim nix-systems/default
  systems = inputs.nixpkgs.lib.systems.flakeExposed;

  # Shim numtide/flake-utils
  flake-utils.lib =
    let
      inherit (inputs.nixpkgs) lib;
      defaultSystems = lib.systems.flakeExposed;
      transpose = inputs.flake-aspects { inherit lib; };
      eachSystem = systems: cb: transpose (lib.genAttrs systems cb);
      eachDefaultSystem = eachSystem defaultSystems;
    in
    {
      inherit defaultSystems eachSystem eachDefaultSystem;
    };
}
