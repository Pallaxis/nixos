{inputs, ...}: {
  flake.modules.nixos.night = {
    imports = with inputs.self.modules.nixos; [
      system-desktop
      nvidia

      hyprland
      hyprland-autologin
      gaming
      xbox-controller
    ];
    networking.hostName = "night";

    services.ratbagd.enable = true;

    # Steam hardware: loads uinput module + Steam controller udev rules
    hardware.steam-hardware.enable = true;

    # NOTE: Steam uses pkgs.steam and the FHS sandbox already exposes /dev.
    # If Moonlight controller input breaks, uncomment this overlay, rebuild night
    # and retest the same game. If it still fails, check Sunshine's virtual
    # gamepad under /dev/input, device permissions and Steam Input.
    # nixpkgs.overlays = [ (self: super: {
    #   steam-run = super.steam-run.overrideAttrs (old: {
    #     extraBwrapArgs = (old.extraBwrapArgs or []) ++ [ "--bind" "/dev/input" "/dev/input" ];
    #   });
    # })];
  };
}
