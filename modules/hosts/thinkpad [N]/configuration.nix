{inputs, ...}: {
  flake.modules.nixos.thinkpad = {
    imports = with inputs.self.modules.nixos; [
      system-desktop
      bluetooth

      hyprland
      hyprland-autologin
      work-packages
    ];
    networking.hostName = "thinkpad";

    # Oclea rule
    services.udev.extraRules = ''
      SUBSYSTEM=="usb", ATTRS{idVendor}=="4255", MODE="0666"
    '';

    # SOM direct link: allow NetworkManager's shared-mode DHCP server
    networking.firewall.interfaces."enp0s20f0u3".allowedUDPPorts = [67];

    # Stops accidental power button presses
    services.logind.settings.Login = {
      HandlePowerKey = "ignore";
      HandlePowerKeyLongPress = "poweroff";
    };

    # PrtSc button used as meta key
    services.keyd = {
      keyboards.caps-swap.settings = {
        main = {
          sysrq = "layer(meta)";
        };
      };
    };
  };
}
