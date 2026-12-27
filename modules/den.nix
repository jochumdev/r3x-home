{
  inputs,
  den,
  ...
}:
{
  imports = [
    inputs.den.flakeModule
    # Import the r3x framework's published aspects from the r3x input
    # (denful.r3x flake output). Locally this is the sibling checkout
    # ../r3x (see follows.nix); pinned via npins for pure flake mode.
    (inputs.den.namespace "r3x" [ inputs.r3x ])
    (inputs.den.namespace "users" false)
  ];

  config._module.args.__findFile = den.lib.__findFile;
}
