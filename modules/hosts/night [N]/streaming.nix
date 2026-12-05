{
  flake.modules.nixos.night = {pkgs, ...}: {
    services.sunshine = {
      enable = true;
      openFirewall = true;

      # NVENC is compiled out of the default package; without CUDA Sunshine
      # falls back to libx264 and logs a misleading capture error.
      package = pkgs.sunshine.override {
        cudaSupport = true;
        cudaPackages = pkgs.cudaPackages;
      };

      # Hyprland is wlroots-based. Without this Sunshine tries the portal and
      # can hang on Hyprland's missing RemoteDesktop interface.
      settings.capture = "wlr";

      # Enable controller input passthrough for Moonlight clients.
      # This ensures Xbox/Steam controllers are properly forwarded
      # from the client to the host games.
      settings = {
        controller = {
          # Enable controller support
          enabled = "true";
          # Use xinput mapping for broader compatibility
          xinput = "true";
          # Map controllers to specific players
          player = "1";
        };
      };
    };
    programs.moonlight-qt.enable = true;
  };
}
