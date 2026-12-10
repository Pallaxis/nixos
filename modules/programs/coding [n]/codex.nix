{
  flake.modules.homeManager.codex = {pkgs, ...}: {
    home.packages = [pkgs.bubblewrap];

    programs.codex = {
      enable = true;
    };
  };
}
