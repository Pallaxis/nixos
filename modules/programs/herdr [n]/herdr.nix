{
  flake.modules.homeManager.herdr = {config, lib, pkgs, ...}: let
    app = "${config.xdg.configHome}/herdr-app";
    inherit (config.catppuccin) flavor accent sources;
    palette = (lib.importJSON "${sources.palette}/palette.json").${flavor};
    colors = lib.mapAttrs (_: color: color.hex) palette.colors;
    ansi = lib.sort (a: b: a.order < b.order) (builtins.attrValues palette.ansiColors);
    theme = "catppuccin-${flavor}";
    themed = config.catppuccin.enable && config.catppuccin.autoEnable;
  in {
    programs.herdr.desktop = {
      enable = true;
      settings.theme = lib.mkIf themed theme;
    };

    xdg.configFile."herdr-app/themes/${theme}.json" = lib.mkIf themed {
      text = builtins.toJSON {
        background = colors.base;
        foreground = colors.text;
        selection = colors.surface2;
        cursor = colors.rosewater;
        ansi = map (c: c.normal.hex) ansi ++ map (c: c.bright.hex) ansi;
        colors = {
          chrome = colors.mantle;
          canvas = colors.crust;
          surface = colors.base;
          popover = colors.mantle;
          raised = colors.surface0;
          hover = colors.surface0;
          selected = colors.surface1;
          border = colors.surface1;
          muted = colors.subtext0;
          dim = colors.overlay1;
          accent = colors.${accent};
          accent_foreground = colors.base;
          working = colors.blue;
          blocked = colors.red;
          done = colors.green;
          idle = colors.overlay1;
        };
      };
    };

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
