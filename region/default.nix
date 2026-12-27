{
  os =
    { lib, ... }:
    {
      # Region-wide timezone/locale (kept in the project, not in the r3x
      # framework templates, so r3x stays project-agnostic).
      time.timeZone = "Europe/Vienna";
      i18n.extraLocaleSettings = {
        LC_ADDRESS = "de_AT.UTF-8";
        LC_IDENTIFICATION = "de_AT.UTF-8";
        LC_MEASUREMENT = "de_AT.UTF-8";
        LC_MONETARY = "de_AT.UTF-8";
        LC_NAME = "de_AT.UTF-8";
        LC_NUMERIC = "de_AT.UTF-8";
        LC_PAPER = "de_AT.UTF-8";
        LC_TELEPHONE = "de_AT.UTF-8";
        LC_TIME = "de_AT.UTF-8";
      };

      nix = {
        optimise.automatic = true;
        settings = {
          substituters = lib.mkForce [
            "https://ncps.home.jochum.dev"
            "https://cache.nixos.org"
          ];
          trusted-public-keys = [
            "ncps.home.jochum.dev:a76FHtNLe746pic7VS2K2d3BBR/QJUyqRUrNTO4BwgE="
            "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
          ];
          connect-timeout = 60;
          stalled-download-timeout = 900;
          download-attempts = 5;
          narinfo-cache-negative-ttl = 10;
        };
      };
    };
}
