{
  flake.modules.nixos.homelab = {
    # Exit node config
    services.tailscale = {
      useRoutingFeatures = "server";
      extraSetFlags = ["--advertise-exit-node"];
    };
  };
}
