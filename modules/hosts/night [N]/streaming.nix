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

      settings = {
        controller = "enabled";
        # Use uinput so Steam doesn't open xpadneo's virtual Bluetooth pad via HIDAPI.
        gamepad = "x360";
      };
    };
  };
}
