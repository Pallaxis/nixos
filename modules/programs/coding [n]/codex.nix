{
  flake.modules.homeManager.codex = {pkgs, ...}: {
    home.packages = [pkgs.bubblewrap];

    programs.codex = {
      enable = true;
      mutableSettings = true;
      settings.approvals_reviewer = "auto_review";
    };
  };
}
