{ inputs, ... }:
{
  perSystem =
    { pkgs, ... }:
    let
      vaultixTools = inputs.r3x.lib.mkVaultixTools {
        inherit pkgs;
        nixosConfigurations = inputs.self.nixosConfigurations or { };
        regionDir = "region";
      };
    in
    {
      packages = {
        terminal = pkgs.callPackage ../../packages/terminal { };

        vaultix-manifest = vaultixTools.manifest;
        vaultix-edit = vaultixTools.edit;
        vaultix-renc = vaultixTools.renc;
        vaultix-tools = vaultixTools;
      };
    };
}
