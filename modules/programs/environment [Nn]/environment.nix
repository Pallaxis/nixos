{
  flake.modules.nixos.environment = {pkgs, ...}: {
    # stuff i'd only need if i had a desktop environment/wm
    environment.systemPackages = with pkgs; [
      brightnessctl
      grimblast
      libsForQt5.qt5ct
      pavucontrol
      wl-clipboard
    ];
  };

  flake.modules.homeManager.environment = {
    fonts.fontconfig.enable = true;
    programs.imv.enable = true;
    programs.mpv.enable = true;
  };
}
