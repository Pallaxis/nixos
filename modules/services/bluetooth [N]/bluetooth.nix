{
  flake.modules.nixos.bluetooth = {
    # Installs bluez (bluetoothctl) and starts bluetoothd.
<<<<<<< HEAD
    hardware.bluetooth = {
      enable = true;
      powerOnBoot = true;
    };
  };
}
||||||| a186bb8
=======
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
>>>>>>> 8d503a645ab8fcaf8669366602658f3018152cf4
