{
  flake.modules.nixos.bluetooth = {
    # Installs bluez (bluetoothctl) and starts bluetoothd.
    # Also configures Xbox controller compatibility settings.
    hardware.bluetooth = {
      enable = true;
      powerOnBoot = true;
      settings.General = {
        experimental = true;
        Privacy = "device";
        JustWorksRepairing = "always";
        Class = "0x000100";
        FastConnectable = true;
      };
    };
  };
}
