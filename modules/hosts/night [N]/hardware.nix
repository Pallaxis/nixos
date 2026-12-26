{
  flake.modules.nixos.night = {
    boot.initrd.availableKernelModules = ["nvme" "xhci_pci" "ahci" "usbhid" "sd_mod"];
    # Load NVIDIA before LUKS unlock so Plymouth can use the monitor's native resolution.
    boot.initrd.kernelModules = ["nvidia" "nvidia_modeset" "nvidia_uvm" "nvidia_drm"];
    boot.kernelParams = [
      "nvme_core.default_ps_max_latency_us=0" # stop NVMe entering a power state it can't wake from
    ];
    boot.kernelModules = ["kvm-amd"];

    # The iD4 stops responding to USB requests if left bound during deep sleep.
    systemd.services.audient-sleep = {
      wantedBy = ["sleep.target"];
      before = ["sleep.target"];
      unitConfig.StopWhenUnneeded = true;
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        RuntimeDirectory = "audient-sleep";
      };
      script = ''
        for dev in /sys/bus/usb/drivers/usb/*-*; do
          [[ -r "$dev/idVendor" && $(<"$dev/idVendor") == 2708 && $(<"$dev/idProduct") == 0009 ]] || continue
          port=''${dev##*/}
          echo "$port" > /sys/bus/usb/drivers/usb/unbind
          echo "$port" >> "$RUNTIME_DIRECTORY/ports"
        done
      '';
      preStop = ''
        [[ -f "$RUNTIME_DIRECTORY/ports" ]] || exit 0
        while read -r port; do
          dev=/sys/bus/usb/devices/$port
          [[ -r "$dev/idVendor" && ! -e "$dev/driver" && $(<"$dev/idVendor") == 2708 && $(<"$dev/idProduct") == 0009 ]] || continue
          echo "$port" > /sys/bus/usb/drivers/usb/bind
        done < "$RUNTIME_DIRECTORY/ports"
      '';
    };

    nixpkgs.hostPlatform = "x86_64-linux";
    hardware.cpu.amd.updateMicrocode = true;
  };
}
