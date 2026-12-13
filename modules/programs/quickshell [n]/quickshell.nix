{
  flake.modules.homeManager.quickshell = {pkgs, ...}: {
    xdg.configFile."quickshell/pallaxis".source = ./pallaxis;
    programs.quickshell = {
      enable = true;
      activeConfig = "pallaxis";
    };
    systemd.user.services.quickshell.Service.Environment = [
      "QT_PLUGIN_PATH=${pkgs.kdePackages.qtstyleplugin-kvantum}/${pkgs.kdePackages.qtbase.qtPluginPrefix}"
    ];
    home.packages = [pkgs.kdePackages.qtdeclarative];
  };
}
