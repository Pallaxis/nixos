{
  flake.modules.homeManager.herdr = {
    programs.herdr.desktop.enable = true;

    # Herdr treats a customized keymap as a complete replacement for its defaults.
    xdg.configFile."herdr-app/keys.json".source = ./keys.json;
  };
}
