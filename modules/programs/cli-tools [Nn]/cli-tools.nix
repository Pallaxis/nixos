{
  flake.modules.nixos.cli-tools = {pkgs, ...}: {
    # Lower level stuff I'd need in any system with a cli
    environment.systemPackages = with pkgs; [
      age
      fd
      file
      fzf
      gdu
      git
      glib
      imagemagick
      jq
      # Polkit loads the Quick Unlock action from the system profile.
      keepassxc
      ldns
      man-pages
      nethogs
      nmap
      nodejs
      parallel
      python3
      tcpdump
      unrar
      unzip
      usbutils
      zip
    ];
  };

  flake.modules.homeManager.cli-tools = {pkgs, ...}: {
    home.packages = with pkgs; [
      cowsay
      fastfetch
      fortune
      lolcat
      nerd-fonts.jetbrains-mono
    ];
  };
}
