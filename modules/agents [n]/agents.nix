{inputs, ...}: {
  flake.modules.homeManager.agents = {
    config,
    lib,
    pkgs,
    ...
  }: let
    inherit (config.home) homeDirectory username;
    # Bubblewrap enforces the boundary. Set false to restore CLI approvals.
    promptFree = true;
    profiles = ["personal" "work" "public"];
    proxyProfiles = profiles;
    clientPath = "/etc/profiles/per-user/${username}/bin:/run/current-system/sw/bin";
    proxyService = profile:
      pkgs.writeText "github-proxy-${profile}.json" (builtins.toJSON {
        inherit profile;
        launcher = ./sandbox.py;
        addon = ./github_proxy.py;
        dns = pkgs.writeText "resolv.conf" "nameserver 10.0.2.3\n";
        bwrap = lib.getExe pkgs.bubblewrap;
        shell = pkgs.runtimeShell;
        slirp = lib.getExe pkgs.slirp4netns;
        mitmdump = lib.getExe' pkgs.mitmproxy "mitmdump";
        path = lib.makeBinPath [pkgs.socat pkgs.coreutils];
      });
    proxyUnit = profile: {
      Unit = {
        Description = "Sandbox GitHub proxy for ${profile}";
        After = ["sops-nix.service"];
        Wants = ["sops-nix.service"];
      };
      Service = {
        ExecStart = "${pkgs.python3}/bin/python3 -I ${./proxy_service.py} ${proxyService profile} %t/github-proxy-${profile} ${config.sops.secrets."github-proxy-${profile}".path}";
        RuntimeDirectory = "github-proxy-${profile}";
        RuntimeDirectoryMode = "0700";
        UMask = "0077";
        LimitCORE = 0;
        TasksMax = 128;
        MemoryMax = "1G";
        Restart = "always";
        RestartSec = 5;
        StandardOutput = "null";
        StandardError = "null";
      };
      Install.WantedBy = ["default.target"];
    };
    proxyGh = pkgs.writeShellScriptBin "gh" ''
      # Copilot probes gh for provider credentials. The placeholder cannot log it in.
      if [[ ''${1-} == auth && ''${2-} == token ]]; then exit 1; fi
      export GH_TOKEN=dummy GH_NO_UPDATE_NOTIFIER=1
      export HTTPS_PROXY=http://127.0.0.1:18080 SSL_CERT_FILE=/run/agent-sandbox/proxy.pem
      exec ${lib.getExe pkgs.gh} "$@"
    '';
    codex = lib.getExe' pkgs.codex "codex";
    # Codex otherwise isolates shell commands from Bubblewrap's network a second time.
    codexWorkspace = pkgs.writeShellScript "codex-workspace" ''
      exec ${codex} \
        -c 'default_permissions="agent"' \
        -c 'permissions.agent.extends=":workspace"' \
        -c 'permissions.agent.network.enabled=true' "$@"
    '';
    sandboxCodex = pkgs.writeShellScript "sandbox-codex" ''
      exec ${pkgs.python3}/bin/python3 -I ${./codex_auth.py} \
        ${
        if promptFree
        then codex
        else codexWorkspace
      } -c 'cli_auth_credentials_store="file"' "$@"
    '';
    extraMounts = {};
    loadSigningKey = pkgs.writeShellScript "load-agent-signing-key" ''
      export SSH_AUTH_SOCK="$1" SSH_ASKPASS_REQUIRE=never
      [[ -f "$2" ]] || exit 0
      # ssh-agent runs in the foreground and may still be opening its socket.
      for attempt in {1..50}; do
        if [[ ! -S "$1" ]]; then
          ${pkgs.coreutils}/bin/sleep 0.1
          continue
        fi
        if ${pkgs.openssh}/bin/ssh-add -q -k "$2" </dev/null; then
          exec ${pkgs.openssh}/bin/ssh-add -T "$2.pub"
        else
          status=$?
          # Only retry connection failures. A locked key needs manual loading.
          [[ $status == 2 ]] || exit "$status"
        fi
        ${pkgs.coreutils}/bin/sleep 0.1
      done
      exit 2
    '';
    gitConfig = pkgs.writeText "agent-gitconfig" ''
      [user]
        name = ${config.programs.git.settings.user.name}
        email = ${config.programs.git.settings.user.email}
        signingKey = /run/agent-sandbox/signing.pub
      [gpg]
        format = ssh
      [commit]
        gpgSign = true
    '';
    openUrl = pkgs.writeShellScriptBin "open-url" ''
      exec ${pkgs.python3}/bin/python3 -I ${./sandbox.py} open-url "$@"
    '';
    settings = pkgs.writeText "agent-sandbox.json" (builtins.toJSON {
      inherit homeDirectory username profiles extraMounts promptFree gitConfig;
      state = "${config.xdg.stateHome}/agent-sandbox";
      notifySend = lib.getExe' pkgs.libnotify "notify-send";
      xdgOpen = lib.getExe' pkgs.xdg-utils "xdg-open";
      ravenCheckout = "public/raven";
      vulkaninfo = "${pkgs.vulkan-tools}/bin/vulkaninfo";
      inherit proxyProfiles;
      proxyStart = pkgs.writeShellScript "github-relay" (builtins.readFile ./proxy_client.sh);
      proxyPath = "${lib.makeBinPath [openUrl proxyGh pkgs.git pkgs.socat pkgs.coreutils]}:${clientPath}";
      signingSocket = "%r/agent-signing/socket";
      tmux = lib.getExe pkgs.tmux;
      bwrap = lib.getExe pkgs.bubblewrap;
      slirp = lib.getExe pkgs.slirp4netns;
      git = lib.getExe pkgs.git;
      shell = "${pkgs.bashInteractive}/bin/bash";
      path = "${lib.makeBinPath [openUrl pkgs.git pkgs.gh]}:${clientPath}";
      nixpkgs = inputs.nixpkgs.outPath;
      instructions = ./sandbox.md;
      opencodeConfig = pkgs.writeText "opencode.json" (builtins.toJSON {
        agents = {
          build.model = "openai/gpt-6.2-sol#medium";
          plan.model = "openai/gpt-6.2-astra#medium";
        };
        plugin = ["@dietrichgebert/ponytail"];
      });
      commands = {
        codex = sandboxCodex;
        copilot = lib.getExe' pkgs.github-copilot-cli "copilot";
        opencode = lib.getExe' pkgs.opencode "opencode";
      };
    });
    launcher = command:
      pkgs.writeShellScriptBin command ''
        exec ${pkgs.python3}/bin/python3 -I ${./sandbox.py} ${settings} ${command} "$@"
      '';
  in {
    imports = with inputs.self.modules.homeManager; [
      agent-skills
      herdr
    ];

    sops.secrets =
      lib.genAttrs (map (profile: "github-proxy-${profile}") proxyProfiles)
      (_: {mode = "0400";});
    home.packages = [
      (launcher "codex")
      # Keep the old host permissions profile out of stock Codex.
      (pkgs.writeShellScriptBin "codex-default" ''
        set -eu
        export CODEX_HOME="$HOME/.codex-default"
        ${pkgs.coreutils}/bin/mkdir -p -m 0700 "$CODEX_HOME"
        exec ${codex} "$@"
      '')
      (launcher "copilot")
      (launcher "opencode")
      pkgs.bubblewrap
      pkgs.slirp4netns
    ];
    systemd.user.tmpfiles.rules =
      map (profile: "d %h/projects/${profile} 0700 - - -") profiles;
    systemd.user.services =
      (lib.listToAttrs (map (profile:
        lib.nameValuePair "github-proxy-${profile}" (proxyUnit profile))
      proxyProfiles))
      // {
        agent-signing = {
          Unit.Description = "Dedicated Git signing agent for sandboxed CLIs";
          Service = {
            ExecStart = "${pkgs.openssh}/bin/ssh-agent -D -a %t/agent-signing/socket";
            # Keep the agent available for manual loading if the key needs a passphrase.
            ExecStartPost = "-${loadSigningKey} %t/agent-signing/socket %h/.ssh/agent-signing";
            RuntimeDirectory = "agent-signing";
            Restart = "on-failure";
          };
          Install.WantedBy = ["default.target"];
        };
      };
  };
}
