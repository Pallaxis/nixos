{
  flake.modules.homeManager.brave-origin = {pkgs, ...}: {
    xdg.mimeApps.defaultApplications = {
      "x-scheme-handler/http" = "brave-origin.desktop";
      "x-scheme-handler/https" = "brave-origin.desktop";
      "application/pdf" = "brave-origin.desktop";
    };

    programs.brave-origin = {
      enable = true;

      extensions = [
        "mnjggcdmjocbbbhaepdhchncahnbgone" # SponsorBlock
        "oboonakemofpalcgghocfoadofidjkkk" # KeePassXC-Browser
      ];

      # needed for the KeePassXC-Browser extension to talk to KeePassXC
      nativeMessagingHosts = [pkgs.keepassxc];
    };
  };
}
