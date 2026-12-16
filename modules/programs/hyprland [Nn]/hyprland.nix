{inputs, ...}: {
  flake.modules.nixos.hyprland = {
    pkgs,
    config,
    ...
  }: {
    home-manager.sharedModules = [
      inputs.self.modules.homeManager.hyprland
    ];

    programs.hyprland = {
      enable = true;
    };

    security.pam.services.hyprlock = {};
    services.upower.enable = true;

    services.greetd = {
      enable = true;
      settings = {
        default_session = {
          command = "${pkgs.tuigreet}/bin/tuigreet --cmd \"${pkgs.systemd}/bin/systemd-cat -t hyprland ${config.programs.hyprland.package}/bin/start-hyprland\"";
          user = "greeter";
        };
      };
    };

    environment.systemPackages = with pkgs; [
      tuigreet
      bibata-cursors
    ];
  };

  flake.modules.homeManager.hyprland = {pkgs, ...}: {
    imports = with inputs.self.modules.homeManager; [
      notes
      quickshell
      screenshot-tool
    ];

    home = {
      packages = [pkgs.playerctl];
      # file.".config/hypr/scripts".source = ./scripts;
      pointerCursor = {
        enable = true;
        package = pkgs.bibata-cursors;
        name = "Bibata-Modern-Ice";
        size = 24;
        hyprcursor.enable = true;
        hyprcursor.size = 24;
        gtk.enable = true;
      };
    };

    xdg.configFile."hypr/hyprland.lua".source = ./hyprland.lua;
    wayland.windowManager.hyprland = {
      enable = true;
      systemd.enable = true;
      systemd.variables = ["--all"];
    };
    services.hyprpolkitagent = {
      enable = true;
      # FIXME: After updating nixpkgs, check pkgs/by-name/hy/hyprpolkitagent/package.nix.
      # Remove this override when its source tag contains ab58143 (`git tag --contains ab58143`
      # in the upstream repo), or when the nixpkgs package applies the equivalent patch.
      package = pkgs.hyprpolkitagent.overrideAttrs (old: {
        patches = (old.patches or []) ++ [
          (pkgs.fetchurl {
            name = "hyprpolkitagent-reregister-after-polkitd-restart.patch";
            url = "https://github.com/hyprwm/hyprpolkitagent/commit/ab58143003739a23c60c22649ee69bb7b892462f.patch";
            hash = "sha256-r9jzX249Ij8Ds0eh6LfGiRMZvuAB4nxXO14Kj9AIeD0=";
          })
        ];
      });
    };
    services.dunst.enable = true;
    gtk = {
      enable = true;
      colorScheme = "dark";
    };
    programs.quickshell = {
      systemd.enable = true;
      systemd.target = "hyprland-session.target";
    };
    systemd.user.services.quickshell.Unit.PartOf = ["hyprland-session.target"];
  };
}
