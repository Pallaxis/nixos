{inputs, ...}: {
  flake.modules.nixos.system-default = {
    imports = with inputs.self.modules.nixos;
      [
        system-minimal
        systemd-boot
        kernel
        firmware
        home-manager
        sops
        locale
        keyd
        networking
        tailscale
        garbageCollect
      ];
  };

  flake.modules.homeManager.system-default = {
    imports = with inputs.self.modules.homeManager;
      [
        system-minimal
        xdg
        sops
        tmux
      ];
  };
}
