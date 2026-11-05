{
  flake.modules.nixos.homelab = {
    boot.initrd.availableKernelModules = ["xhci_pci" "ahci" "nvme" "usbhid" "usb_storage" "sd_mod"];
    boot.kernelModules = ["kvm-intel"];
    # BIOS reports the HDMI/DP pins as disconnected on this HP; force them on.
    boot.extraModprobeConfig = "options snd_hda_codec_hdmi enable_all_pins=1";

    nixpkgs.hostPlatform = "x86_64-linux";
    hardware.cpu.intel.updateMicrocode = true;
  };
}
