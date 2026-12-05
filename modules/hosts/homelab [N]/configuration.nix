{inputs, ...}: {
  flake.modules.nixos.homelab = {pkgs, ...}: {
    imports = with inputs.self.modules.nixos; [
      system-cli
      ssh
      nixflix
      blocky
      bluetooth

      tv
      bluetooth
      gaming
    ];
    networking.hostName = "homelab";

    security.sudo.wheelNeedsPassword = false;

    hardware.xpadneo.enable = true;

    hardware.graphics = {
      enable = true;
      extraPackages = with pkgs; [
        intel-media-driver
        libvdpau-va-gl
      ];
    };
    environment.systemPackages = with pkgs; [libva-utils];

    # Sunshine game stream host
    services.sunshine = {
      enable = true;
      capSysAdmin = true;
      openFirewall = true;
      package = pkgs.sunshine;
      settings.capture = "wlr";
    };
  };
}
