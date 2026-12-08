{
  flake.modules.nixos.nvidia = {
    hardware = {
      graphics.enable = true;
      nvidia.open = true;
      nvidia.modesetting.enable = true;
      nvidia.powerManagement.enable = true;
    };
    services.xserver.videoDrivers = ["nvidia"];

    # allows nvidia to load in early boot
    # boot.initrd.kernelModules = ["nvidia" "nvidia_modeset" "nvidia_uvm" "nvidia_drm"];
    # boot.kernelParams = ["nvidia-drm.fbdev=1"];
  };
}
