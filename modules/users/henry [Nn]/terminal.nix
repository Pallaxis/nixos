{
  flake.modules.homeManager.henry = {
    config,
    lib,
    pkgs,
    ...
  }: {
    programs.foot = {
      enable = true;
      settings = {
        main = {
          font = "JetbrainsMono Nerd Font Mono:size=11";
          pad = "5x5 center";
          term = "foot";
        };
        bell.system = false;
      };
    };

    programs.fzf = {
      enable = true;
      enableZshIntegration = true;
    };

    programs.ripgrep = {
      enable = true;
      arguments = ["--smart-case"];
    };

    programs.tealdeer = {
      enable = true;
      enableAutoUpdates = true;
    };

    programs.taskwarrior = {
      enable = true;
      package = pkgs.taskwarrior3;
    };

    programs.yazi.enable = true;

    xdg.desktopEntries.yazi-foot = {
      name = "Yazi in Foot";
      exec = "${lib.getExe config.programs.foot.package} ${lib.getExe config.programs.yazi.package} %f";
      mimeType = ["inode/directory"];
      noDisplay = true;
      terminal = false;
    };
    xdg.mimeApps.defaultApplications."inode/directory" = "yazi-foot.desktop";

    programs.eza.enable = true;

    programs.btop = {
      enable = true;
      settings = {
        vim_keys = true;
        update_ms = "1000";
      };
    };

    programs.bat = {
      enable = true;
      config = {
        map-syntax = "*.conf:INI";
      };
    };
  };
}
