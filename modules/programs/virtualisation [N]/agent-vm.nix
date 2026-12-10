{inputs, ...}: {
  flake.modules.nixos.agent-vm = {config, lib, pkgs, ...}: let
    sshPort = 22222;
    home = config.users.users.henry.home;
    repoPath = "${home}/.nixos";
    guest = inputs.nixpkgs.lib.nixosSystem {
      modules = [
        ({modulesPath, pkgs, ...}: {
          imports = [(modulesPath + "/virtualisation/qemu-vm.nix")];

          nixpkgs.hostPlatform = "x86_64-linux";
          networking.hostName = "agent-vm";
          system.stateVersion = "26.11";

          virtualisation = {
            graphics = false;
            cores = 4;
            memorySize = 8192;
            diskSize = 32768;
            qemu.forceAccel = true;
            useNixStoreImage = true;
            writableStore = true;
            writableStoreUseTmpfs = false;
            forwardPorts = [{
              host.address = "127.0.0.1";
              host.port = sshPort;
              guest.port = 22;
            }];
            sharedDirectories = lib.mkForce {
              repo = {
                source = ''"$AGENT_VM_REPO"'';
                target = "/workspace/repo";
                writable = true;
                cache = "never";
              };
              skills = {
                source = ''"$TMPDIR"/skills'';
                target = "/etc/codex/skills";
              };
            };
          };

          users.users.henry = {
            isNormalUser = true;
            uid = 1000;
            openssh.authorizedKeys.keys = config.users.users.henry.openssh.authorizedKeys.keys;
          };
          services.openssh = {
            enable = true;
            settings = {
              PasswordAuthentication = false;
              KbdInteractiveAuthentication = false;
              PermitRootLogin = "no";
            };
          };
          nix.settings.experimental-features = ["nix-command" "flakes"];
          environment.systemPackages = with pkgs; [codex git tmux];
        })
      ];
    };
    startAgentVm = pkgs.writeShellApplication {
      name = "start-agent-vm";
      runtimeInputs = [pkgs.coreutils pkgs.git];
      text = ''
        if [[ $# != 1 ]] || ! repo=$(git -C "$1" rev-parse --show-toplevel); then
          echo 'Usage: start-agent-vm <path inside a Git checkout>' >&2
          exit 2
        fi
        if [[ ! -d "$repo/.git" || "$repo" == *:* ]]; then
          echo 'Use a standalone checkout whose path contains no colons.' >&2
          exit 2
        fi

        umask 077
        state_dir="''${XDG_STATE_HOME:-$HOME/.local/state}/agent-vm"
        mkdir -p -- "$state_dir"
        export AGENT_VM_REPO="$repo"
        export NIX_DISK_IMAGE="$state_dir/agent-vm.qcow2"
        TMPDIR=$(mktemp -d /tmp/agent-vm.XXXXXXXX)
        export TMPDIR USE_TMPDIR=1
        trap 'rm -rf -- "$TMPDIR"' EXIT

        mkdir -- "$TMPDIR/skills"
        for skills_dir in "$HOME/.agents/skills" "''${CODEX_HOME:-$HOME/.codex}/skills"; do
          for skill in "$skills_dir"/*; do
            staged_skill="$TMPDIR/skills/$(basename -- "$skill")"
            if [[ -f "$skill/SKILL.md" && ! -e "$staged_skill" ]]; then
              cp -a -- "$skill/." "$staged_skill"
            fi
          done
        done

        printf 'Sharing %s read-write. Run codex-vm in another terminal once the guest boots.\n' "$repo"
        vm_args=()
        if [[ -n "''${RUNTIME_DIRECTORY:-}" ]]; then
          vm_args=(-serial stdio -monitor "unix:$RUNTIME_DIRECTORY/monitor,server=on,wait=off")
        fi
        ${lib.getExe guest.config.system.build.vm} "''${vm_args[@]}"
      '';
    };
  in {
    users.users.henry.extraGroups = ["kvm"];
    systemd.services.agent-vm = {
      description = "Codex agent VM";
      wantedBy = ["multi-user.target"];
      after = ["network.target"];
      unitConfig.RequiresMountsFor = [home repoPath];
      path = [pkgs.coreutils pkgs.socat];
      serviceConfig = {
        User = "henry";
        RuntimeDirectory = "agent-vm";
        RuntimeDirectoryMode = "0700";
        ExecStart = "${lib.getExe startAgentVm} ${repoPath}";
        TimeoutStopSec = "90s";
      };
      preStop = ''
        if [[ -n "''${MAINPID:-}" && -S "$RUNTIME_DIRECTORY/monitor" ]]; then
          printf 'system_powerdown\r' | socat -t 5 -T 5 - "UNIX-CONNECT:$RUNTIME_DIRECTORY/monitor" >/dev/null
          # Let the guest shut down before systemd sends signals to the service.
          tail --pid="$MAINPID" -f /dev/null
        fi
      '';
    };
    environment.systemPackages = [
      startAgentVm
      (pkgs.writeShellApplication {
        name = "codex-vm";
        runtimeInputs = [pkgs.openssh];
        text = ''
          exec ssh -t -o ForwardAgent=no -o HostKeyAlias=agent-vm \
            -L localhost:1455:localhost:1455 -p ${toString sshPort} henry@127.0.0.1 \
            'codex --sandbox danger-full-access -C /workspace/repo'
        '';
      })
    ];
  };
}
