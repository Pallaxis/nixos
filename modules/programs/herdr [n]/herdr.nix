{
  flake.modules.homeManager.herdr = {config, pkgs, ...}: let
    app = "${config.xdg.configHome}/herdr-app";
  in {
    programs.herdr.desktop.enable = true;

    # Herdr treats a customized keymap as a complete replacement for its defaults.
    xdg.configFile."herdr-app/keys.json".source = ./keys.json;

    # Herdr installs its panel scripts on first launch and updates them on upgrade.
    systemd.user.paths.herdr-panel-focus = {
      Unit.Description = "Watch for Herdr panel installation";
      Path.PathChanged = "${app}/installed.json";
      Install.WantedBy = ["default.target"];
    };
    systemd.user.services.herdr-panel-focus = {
      Unit.Description = "Enable directional keyboard focus in Herdr panels";
      Service = {
        Type = "oneshot";
        ExecStart = "${pkgs.python3}/bin/python3 ${./focus.py} \"${app}/mods\"";
      };
      Install.WantedBy = ["default.target"];
    };
  };
}
