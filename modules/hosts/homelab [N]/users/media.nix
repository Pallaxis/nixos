{
  flake.modules.nixos.homelab = {pkgs, ...}: {
    users.users.media = {
      isNormalUser = true;
      hashedPassword = "!";
      shell = "${pkgs.shadow}/bin/nologin";
    };

    services.displayManager = {
      autoLogin = {
        enable = true;
        user = "media";
      };
      sddm.autoLogin.relogin = true;
    };

    home-manager.users.media = {
      home.stateVersion = "26.05";
      programs.brave-origin.enable = true;

      xdg.mimeApps = {
        enable = true;
        defaultApplications = {
          "x-scheme-handler/http" = "brave-origin.desktop";
          "x-scheme-handler/https" = "brave-origin.desktop";
        };
      };
    };
  };
}
