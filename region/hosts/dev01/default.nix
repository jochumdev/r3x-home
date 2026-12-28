{
  # dev01 has no YubiKey attached: r3j0 signs commits with a local software
  # key (~/.ssh/id_ed25519_dev01) instead of the sk keys used on hosts with
  # a YubiKey. Other users on dev01 keep their own defaults.
  #
  # Pubkey: ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIKea37IHH0M58kBMY0cpe3g7YuSHvD95ZCBOsCTq7ck
  # Fingerprint: SHA256:+kBiEjVrzKmFk8gRLcEjn4fAXIaYAoLZWavjI2BwHDM (r3j0@dev01)
  #
  # The private key is deployed via vaultix (encrypted form committed at
  # ./secrets/id_ed25519_dev01.age, re-encrypted per-host cache in
  # region/secrets/cache/dev01). To (re-)create the encrypted secret from the
  # plaintext key on a machine with the admin YubiKey:
  #
  #   nix run .#vaultix-edit -- region/hosts/dev01/secrets/id_ed25519_dev01.age
  #   # paste the plaintext key into the editor, save
  #   nix run .#vaultix-renc
  #   git add region/hosts/dev01 region/secrets/cache
  #
  # Both the declaration below and the home-manager wiring are guarded by
  # pathExists / attr existence so evaluation stays clean while the .age file
  # does not exist yet.
  #
  # Priorities: the user aspect sets git signing.key at normal priority and
  # jj signing.key at mkForce (50), so the git override uses mkForce and the
  # jj override needs mkOverride 40 (lower wins) to take precedence.
  os =
    { config, lib, ... }:
    let
      keyAge = ./id_ed25519_dev01.age;
    in
    lib.mkIf ((config.vaultix.enable or false) && builtins.pathExists keyAge) {
      vaultix.secrets.id_ed25519_dev01 = {
        file = keyAge;
        owner = "r3j0";
        mode = "0400";
      };
    };

  homeManager =
    {
      config,
      lib,
      user ? null,
      osConfig ? null,
      ...
    }:
    let
      isR3j0 = user != null && user.userName == "r3j0";
      hasSecret =
        osConfig != null
        && (osConfig.vaultix or { }) ? secrets
        && (osConfig.vaultix.secrets or { }) ? id_ed25519_dev01;
    in
    lib.optionalAttrs isR3j0 (
      {
        programs.git.signing.key = lib.mkForce "~/.ssh/id_ed25519_dev01.pub";
        programs.jujutsu.settings.signing.key = lib.mkOverride 40 "~/.ssh/id_ed25519_dev01.pub";

        # Public key is not secret: committed next to this file.
        home.file.".ssh/id_ed25519_dev01.pub".source = ./id_ed25519_dev01.pub;
      }
      // lib.optionalAttrs hasSecret {
        # Private key: symlink to the vaultix-decrypted secret (runtime path,
        # hence mkOutOfStoreSymlink, same pattern as the gh hosts.yml template).
        home.file.".ssh/id_ed25519_dev01".source =
          config.lib.file.mkOutOfStoreSymlink osConfig.vaultix.secrets.id_ed25519_dev01.path;
      }
    );
}
