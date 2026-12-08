{inputs, ...}: {
  flake.modules.nixos.night = {pkgs, ...}: {
    imports = with inputs.self.modules.nixos; [
      sunshine
    ];
    services.sunshine = {
      # NVENC is compiled out of the default package; without CUDA Sunshine
      # falls back to libx264 and logs a misleading capture error.
      package = pkgs.sunshine.override {
        cudaSupport = true;
        cudaPackages = pkgs.cudaPackages;
      };

      # Hyprland is wlroots-based. Without this Sunshine tries the portal and
      # can hang on Hyprland's missing RemoteDesktop interface.
      settings = {
        controller = "enabled";
        gamepad = "xone";
      };
    };
  };
}
