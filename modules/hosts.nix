{
  inputs,
  lib,
  r3x,
  ...
}:
let
  # This project is a single region: all host data lives in ./region.
  regionDir = ../region;
  hostsDir = regionDir + "/hosts";

  allHosts =
    if builtins.pathExists hostsDir then
      builtins.attrNames (
        lib.filterAttrs (name: type: type == "directory" && !lib.hasPrefix "." name) (
          builtins.readDir hostsDir
        )
      )
    else
      [ ];

  mkHost =
    name:
    let
      dir = hostsDir + "/${name}";

      regionSettings =
        if builtins.pathExists (regionDir + "/settings.json") then
          builtins.fromJSON (builtins.readFile (regionDir + "/settings.json"))
        else
          { };

      hostSettings =
        if builtins.pathExists (dir + "/settings.json") then
          builtins.fromJSON (builtins.readFile (dir + "/settings.json"))
        else
          { };

      # Merges host settings on top of region settings
      settings = lib.recursiveUpdate regionSettings hostSettings;

      usersAttr =
        if settings ? users then
          settings.users
        else
          {
            nixos = {
              groups = [ ];
            };
          };

      userValidation =
        assert lib.assertMsg (builtins.isAttrs usersAttr)
          "Host '${name}': settings.users must be an attribute set or list of users";
        assert lib.assertMsg (usersAttr != { }) "Host '${name}': settings.users must not be empty";
        assert lib.assertMsg (lib.all (u: builtins.isAttrs usersAttr.${u}) (
          builtins.attrNames usersAttr
        )) "Host '${name}': user definitions in settings.users must be attribute sets";
        true;

      userNames = builtins.seq userValidation (builtins.attrNames usersAttr);

      getUserAttrs =
        userName:
        let
          userJson = regionDir + "/users" + "/${userName}" + "/settings.json";
        in
        builtins.fromJSON (builtins.readFile userJson);

      mkUser =
        userName: userConfig:
        let
          baseAttrs = getUserAttrs userName;
          extraUserAttrs = removeAttrs userConfig [ "groups" ];
        in
        baseAttrs
        // extraUserAttrs
        // {
          inherit (userConfig) groups;
          includes = (baseAttrs.includes or [ ]) ++ (extraUserAttrs.includes or [ ]);
        };

      hostUsers = lib.mapAttrs (
        userName: userConfig:
        mkUser userName (if builtins.isAttrs userConfig then userConfig else { groups = [ ]; })
      ) usersAttr;

      templateName = settings.template or "devcontainer";

      aspect =
        r3x.templates.${templateName}
          or (throw "Host '${name}' specified unknown template '${templateName}'");

      regionModules = lib.optional (builtins.pathExists (regionDir + "/default.nix")) (
        import (regionDir + "/default.nix")
      );

      extraModules = lib.optional (builtins.pathExists (dir + "/default.nix")) (
        import (dir + "/default.nix")
      );

      settingsAspect = {
        nixos =
          { config, ... }:
          {
            options.settings = {
              disk = lib.mkOption {
                type = lib.types.nullOr lib.types.str;
                default = settings.disk or null;
              };
              template = lib.mkOption {
                type = lib.types.str;
                default = templateName;
              };
              hostName = lib.mkOption {
                type = lib.types.str;
                default = name;
              };
              domain = lib.mkOption {
                type = lib.types.nullOr lib.types.str;
                default = settings.domain or null;
              };
              users = lib.mkOption {
                type = lib.types.listOf lib.types.str;
                default = userNames;
                description = "List of users for this host.";
              };
              # Directory of this host inside the project tree
              # (region/hosts/<name>). Framework aspects (vaultix, garm,
              # desktop template) use it to locate host-specific files
              # without hardcoding the project layout.
              hostDir = lib.mkOption {
                type = lib.types.nullOr lib.types.path;
                default = dir;
                description = "Host directory inside the project tree.";
              };
              # Override for the vaultix secret cache path (relative to the
              # flake root). Defaults to ./region/secrets/cache.
              vaultixCache = lib.mkOption {
                type = lib.types.nullOr lib.types.str;
                default = null;
                description = "Vaultix secret cache path, relative to the flake root.";
              };
              # Project users directory (modules/users) holding per-user files
              # like u2f_mappings. Framework aspects (yubikey) read it through
              # the glue contract instead of relative paths.
              usersDir = lib.mkOption {
                type = lib.types.nullOr lib.types.path;
                default = ./users;
                description = "Project users directory (per-user files like u2f_mappings).";
              };
            };

            config = {
              # Merged region/host settings.json, for template specific keys.
              # Kept out of the options above so no list of known keys needs
              # maintaining.
              _module.args.hostSettings = settings;

              networking.hostName = lib.mkForce name;
              networking.domain = lib.mkDefault (settings.domain or null);
              users.users = lib.mapAttrs (
                _userName: userConfig:
                lib.optionalAttrs (userConfig ? groups) {
                  extraGroups = userConfig.groups;
                }
              ) usersAttr;

              # Wire vaultix to this project's flake. This glue is evaluated in
              # the project itself, so inputs.self is the project's own flake
              # (the r3x.vaultix aspect must not set this: published aspects
              # would close over the publisher's self). The secret cache lives
              # at ./region/secrets/cache, relative to the flake root;
              # override per host via settings.vaultixCache.
              vaultix.settings.flake = lib.mkIf (config ? vaultix) (
                inputs.self
                // {
                  outPath = inputs.self.outPath or ../.;
                  vaultix = (inputs.self.vaultix or { }) // {
                    cache =
                      if config.settings.vaultixCache != null then
                        config.settings.vaultixCache
                      else
                        "./region/secrets/cache";
                  };
                }
              );
            };
          };
      };
    in
    {
      # Host aspect content lives in den.aspects.<name> (the vix layout), so
      # den resolves the host's aspect tree by name. The entity declaration
      # itself only carries the users. This matters for anything that
      # re-resolves the host's `aspect` option, e.g. the host-aspects battery
      # projecting homeManager content into users.
      hostAspect = {
        includes = [
          aspect
          settingsAspect
        ]
        ++ regionModules
        ++ extraModules;
      };
      users = hostUsers;
    };

  allEntities = builtins.listToAttrs (
    map (name: {
      inherit name;
      value = mkHost name;
    }) allHosts
  );
in
let
  # Authorized keys of all project users, trusted on the live ISO.
  liveAuthorizedKeys = builtins.filter builtins.pathExists (
    map (u: ./users + "/${u}/authorized_keys") (builtins.attrNames (builtins.readDir ./users))
  );
in
{
  den.aspects = (lib.mapAttrs (_: entity: entity.hostAspect) allEntities) // {
    live = {
      includes = [ r3x.templates.live ];
      nixos = {
        users.users.root.openssh.authorizedKeys.keyFiles = liveAuthorizedKeys;
        users.users.nixos.openssh.authorizedKeys.keyFiles = liveAuthorizedKeys;
      };
    };
  };
  den.hosts.x86_64-linux = (lib.mapAttrs (_: entity: { users = entity.users; }) allEntities) // {
    live = {
      iso = true;
    };
  };
}
