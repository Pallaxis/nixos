{inputs, ...}: {
  flake.modules.nixos.thinkpad = {pkgs, ...}: {
    imports = with inputs.self.modules.nixos; [
      henry
    ];
    home-manager.users.henry = {
      imports = [
        inputs.self.modules.homeManager.system-desktop
      ];

      programs.chromium.enable = true;
      programs.libreoffice = {
        enable = true;
        package = pkgs.libreoffice-stable;
      };

      programs.zsh.shellAliases.ffplay = "ffplay -fflags nobuffer -flags low_delay -probesize 32 -analyzeduration 1";
    };
  };
}
