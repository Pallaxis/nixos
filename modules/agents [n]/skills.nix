{
  flake.modules.homeManager.agent-skills = {lib, pkgs, ...}: let
    dependencies = [pkgs.python3 pkgs.git pkgs.openssh pkgs.libnotify];
    skillsBin = "$HOME/.agents/bin";
  in {
    home.packages = dependencies;
    home.sessionPath = [skillsBin];
    # Existing desktop sessions can inherit a PATH from before activation.
    programs.zsh.initContent = lib.mkAfter ''
      path=("${skillsBin}" "''${path[@]}")
    '';

    systemd.user.services.agent-skills-check = {
      Unit = {
        Description = "Sync approved agent skills and report pending updates";
        ConditionFileIsExecutable = "%h/.agents/bin/agent-skills";
      };
      Service = {
        Type = "exec";
        Environment = "PATH=${lib.makeBinPath dependencies}:/run/current-system/sw/bin";
        ExecStart = pkgs.writeShellScript "agent-skills-check" ''
          until ssh-add -T "$HOME/.ssh/id_ed25519.pub" 2>/dev/null; do
            sleep 15m
          done

          export GIT_SSH_COMMAND="ssh -o BatchMode=yes -o ConnectTimeout=15"
          exec ${pkgs.coreutils}/bin/timeout 10m "$HOME/.agents/bin/agent-skills" sync --notify
        '';
      };
    };

    systemd.user.timers.agent-skills-check = {
      Unit.Description = "Sync approved agent skills daily";
      Timer = {
        OnCalendar = "daily";
        Persistent = true;
        RandomizedDelaySec = "15min";
      };
      Install.WantedBy = ["timers.target"];
    };
  };
}
