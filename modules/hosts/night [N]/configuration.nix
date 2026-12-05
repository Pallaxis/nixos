{inputs, ...}: {
  flake.modules.nixos.night = {
    imports = with inputs.self.modules.nixos; [
      system-desktop
      nvidia

      hyprland
      gaming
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
        postInstall = (old.postInstall or "") + ''
          substituteInPlace $out/bin/steam-run \
            --replace '--dev-bind /dev /dev' '--dev-bind /dev /dev --bind /dev/input /dev/input'
        '';
      });
    })];
  };
}
