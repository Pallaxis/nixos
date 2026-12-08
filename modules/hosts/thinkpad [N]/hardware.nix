{
  flake.modules.nixos.thinkpad = {pkgs, ...}: {
    boot.initrd.availableKernelModules = ["xhci_pci" "nvme" "usb_storage" "sd_mod" "rtsx_pci_sdmmc"];
    boot.kernelModules = ["kvm-intel"];

    nixpkgs.hostPlatform = "x86_64-linux";
    hardware.cpu.intel.updateMicrocode = true;
    hardware.graphics.extraPackages = [pkgs.intel-media-driver];
  };
}
