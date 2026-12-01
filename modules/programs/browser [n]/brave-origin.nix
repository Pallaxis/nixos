{
  flake.modules.homeManager.brave-origin = {pkgs, ...}: {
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
