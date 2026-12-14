{
  flake.modules.nixos.homelab = {config, lib, ...}: {
    homelab.tailscale.httpsServices = lib.mkIf config.nixflix.enable {
      jellyfin = "http://localhost:8096";
      lidarr = "http://localhost:8686";
      prowlarr = "http://localhost:9696";
      qbittorrent = "http://192.168.15.1:8282";
      radarr = "http://localhost:7878";
      seerr = "http://localhost:5055";
      sonarr = "http://localhost:8989";
    };
  };
}
