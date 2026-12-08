{
  flake.modules.nixos.hyprland-autologin = {config, pkgs, ...}: {
    services.greetd.settings.initial_session = {
      command = "${pkgs.systemd}/bin/systemd-cat -t hyprland ${config.programs.hyprland.package}/bin/start-hyprland";
      user = "henry";
    };
  };
}
