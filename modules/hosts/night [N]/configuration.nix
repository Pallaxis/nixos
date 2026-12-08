{inputs, ...}: {
  flake.modules.nixos.night = {
    imports = with inputs.self.modules.nixos; [
      system-desktop
      nvidia

      hyprland
      hyprland-autologin
      gaming
      xbox-controller
      brightness
    ];
    networking.hostName = "night";

    services.ratbagd.enable = true;

    # Steam hardware: loads uinput module + Steam controller udev rules
    hardware.steam-hardware.enable = true;

    # Patch steam-run to bind-mount /dev/input into the bubblewrap container,
    # so Steam can see the virtual gamepad Sunshine creates via libvirtualhid/uinput.
    nixpkgs.overlays = [ (self: super: {
      steam-run = super.steam-run.overrideAttrs (old: {
        extraBwrapArgs = (old.extraBwrapArgs or []) ++ [ "--bind" "/dev/input" "/dev/input" ];
      });
    })];
  };
}
