{
  flake.modules.nixos.zombie = {
    boot.initrd.availableKernelModules = [ "nvme" "xhci_pci" "usb_storage" "sd_mod" ];
    boot.kernelParams = [
      "nvme_core.default_ps_max_latency_us=0" # stop NVMe entering a power state it can't wake from
    ];
    boot.kernelModules = ["kvm-amd"];

    nixpkgs.hostPlatform = "x86_64-linux";
    hardware.cpu.amd.updateMicrocode = true;
  };
}
