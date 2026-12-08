{
  flake.modules.nixos.nixflix-downloaders = {config, lib, ...}: lib.mkIf config.nixflix.enable {
    sops.secrets = lib.genAttrs [
      "wireguard/conf"
    ] (_: {sopsFile = config.nixflixDeployment.secretsFile;});

    nixflix.vpn = {
      enable = true;
      wgConfFile = config.sops.secrets."wireguard/conf".path;
    };
  };
}
