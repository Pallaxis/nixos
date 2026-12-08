{
  flake.modules.nixos.sunshine = {
    services.sunshine = {
      enable = true;
      openFirewall = true;
      settings.capture = "wlr";
    };
  };
}
