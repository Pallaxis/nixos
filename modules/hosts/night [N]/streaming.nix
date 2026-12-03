{
  flake.modules.nixos.night = {
    services.sunshine = {
      enable = true;
      openFirewall = true;

      # Hyprland is wlroots-based. Without this Sunshine tries the portal and
      # can hang on Hyprland's missing RemoteDesktop interface.
      settings.capture = "wlr";
    };
    programs.moonlight-qt.enable = true;
  };
}
