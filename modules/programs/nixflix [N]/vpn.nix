{
  flake.modules.nixos.nixflix = {config, ...}: {
    nixflix.vpn = {
      enable = true;
      wgConfFile = config.sops.secrets."wireguard/conf".path;
      allowedIngress = ["192.168.68.0/22"];
    };
  };
}
