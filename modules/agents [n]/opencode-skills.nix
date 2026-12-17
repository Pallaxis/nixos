{
  flake.modules.homeManager.opencode-skills = {lib, pkgs, ...}: let
    skillsRepos = {
      reef-agents-update = "agents";
      rvp-agents-update = "rvp-agents";
    };
  in {
    programs.opencode.settings.skills = [
      "~/git/agents/skills"
      "~/git/rvp-agents/skills"
    ];

    systemd.user.services = lib.mapAttrs (_: repo: {
      Unit.Description = "Update ${repo} opencode skills repo";
      Service = {
        Type = "exec";
        ExecStart = ''${pkgs.git}/bin/git -C %h/git/${repo} -c "core.sshCommand=ssh -o BatchMode=yes" pull --ff-only'';
        Environment = ["PATH=${pkgs.openssh}/bin:${pkgs.git}/bin"];
        Restart = "on-failure";
        RestartSec = "30min";
      };
    }) skillsRepos;

    systemd.user.timers = lib.mapAttrs (_: repo: {
      Unit.Description = "Daily update of ${repo} opencode skills repo";
      Timer = {
        OnCalendar = "daily";
        Persistent = true;
        RandomizedDelaySec = "15min";
      };
      Install.WantedBy = ["timers.target"];
    }) skillsRepos;
  };
}
