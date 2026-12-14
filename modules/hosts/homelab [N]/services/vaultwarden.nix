{
  flake.modules.nixos.homelab = {config, lib, ...}: let
    vaultwarden = config.services.vaultwarden;
  in {
    services.vaultwarden = {
      enable = true;
      domain = "vaultwarden.panthera-court.ts.net";
      config = {
        ROCKET_ADDRESS = "127.0.0.1";
        ROCKET_PORT = 8222;
      };
    };

    homelab.tailscale.httpsServices = lib.mkIf vaultwarden.enable {
      vaultwarden = "http://${vaultwarden.config.ROCKET_ADDRESS}:${toString vaultwarden.config.ROCKET_PORT}";
    };
  };
}
