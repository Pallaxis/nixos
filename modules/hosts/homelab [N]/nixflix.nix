{
  flake.modules.nixos.homelab = {
    # Radarr was blocking rebuilds.
    nixflix.enable = false;
    nixflixDeployment.secretsFile = ../../../secrets/homelab.yaml;
    nixflix.seerr.jellyfin.externalHostname = "https://jellyfin.panthera-court.ts.net";
    nixflix.vpn.allowedIngress = ["192.168.68.0/22"];
  };
}
