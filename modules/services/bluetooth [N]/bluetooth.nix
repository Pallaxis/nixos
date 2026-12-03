{
  flake.modules.nixos.bluetooth = {
    # Installs bluez (bluetoothctl) and starts bluetoothd.
    hardware.bluetooth = {
      enable = true;
      powerOnBoot = true;
    };
  };
}
