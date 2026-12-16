{
  flake.modules.nixos.environment = {pkgs, ...}: {
    # stuff i'd only need if i had a desktop environment/wm
    environment.systemPackages = with pkgs; [
      brightnessctl
      grimblast
      imv
      libsForQt5.qt5ct
      mpv
      pavucontrol
      wl-clipboard
    ];
  };

  flake.modules.homeManager.environment.fonts.fontconfig.enable = true;
}
