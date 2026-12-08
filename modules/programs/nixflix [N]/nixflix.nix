{inputs, ...}: {
  flake.modules.nixos.nixflix = {
    config,
    lib,
    ...
  }: {
    imports = [inputs.nixflix.nixosModules.default];

    options.nixflixDeployment.secretsFile = lib.mkOption {
      type = lib.types.path;
      description = "SOPS file for the selected Nixflix features.";
    };

    config.nixflix = {
      mediaUsers = lib.attrNames (lib.filterAttrs (_: user: user.isNormalUser) config.users.users);
      postgres.enable = true;
      theme = {
        enable = true;
        name = "overseerr";
      };
    };
  };
}
