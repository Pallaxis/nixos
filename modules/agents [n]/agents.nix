{inputs, ...}: {
  flake.modules.homeManager.agents = {
    config,
    lib,
    pkgs,
    ...
  }: let
    credentialDirs = [
      ".gnupg"
      ".aws"
      ".config/sops"
      ".config/sops-nix"
      ".config/age"
      ".local/share/keyrings"
      ".password-store"
      ".kube"
    ];
    systemDirs = ["/etc/sops"];
    credentialPaths = map (dir: "${config.home.homeDirectory}/${dir}") credentialDirs ++ systemDirs;
    # SOPS rotates the symlinks. Protect the generation directories as well.
    secretPatterns = ["/run/secrets*" "/run/user/*/secrets*"];
    credentialFiles = [
      ".config/gh/hosts.yml"
      ".git-credentials"
      ".docker/config.json"
      ".npmrc"
      ".pypirc"
      ".netrc"
      ".config/rclone/rclone.conf"
    ];
    # OpenCode 2 stores credentials in its database alongside session data.
    authPaths = {
      codex = [".codex/auth.json"];
      copilot = [
        ".copilot/config.json"
        ".copilot/providers.json"
        ".copilot/mcp-config.json"
        ".copilot/mcp-oauth-config"
      ];
      opencode = [".local/share/opencode"];
    };
    privatePaths = command:
      map (path: "${config.home.homeDirectory}/${path}")
      (credentialFiles ++ lib.concatLists (lib.attrValues (removeAttrs authPaths [command])));
    # Codex walks all of /run for globs and cannot mask the /run/secrets symlink.
    deniedPaths = command:
      credentialPaths
      ++ (if command == "codex" then ["/run/secrets.d"] else secretPatterns)
      ++ privatePaths command;

    sandbox = package: command: let
      launcher = pkgs.writeShellScriptBin command ''
        set -eu
        masks=()
        for path in ${lib.escapeShellArgs (credentialPaths ++ privatePaths command)} /run/secrets* /run/user/"$UID"/secrets*; do
          # Cover the target of symlinks such as /run/secrets.
          if [[ -d "$path" ]]; then
            mask=${pkgs.emptyDirectory}
          elif [[ -f "$path" ]]; then
            mask=${pkgs.writeText "empty-credential" ""}
          else
            continue
          fi
          target=$(${pkgs.coreutils}/bin/realpath -e -- "$path")
          masks+=(--ro-bind "$mask" "$target")
        done

        # Store files appear owned by nobody in a user namespace. OpenSSH
        # requires the user config and included files to belong to root or us.
        sshInclude=/run/current-system/systemd/lib/systemd/ssh_config.d/20-systemd-ssh-proxy.conf
        if [[ -f "$sshInclude" ]]; then
          includePath=$(${pkgs.coreutils}/bin/realpath -e -- "$sshInclude")
          exec {includeFd}<"$includePath"
          masks+=(--perms 0444 --ro-bind-data "$includeFd" "$includePath")
        fi

        # Rebuild a read-only SSH directory inside the mount namespace.
        sshDir=${lib.escapeShellArg config.home.homeDirectory}/.ssh
        if [[ -L "$sshDir" ]]; then
          echo "Refusing to sandbox a symlinked SSH directory" >&2
          exit 1
        fi
        if [[ -d "$sshDir" ]]; then
          masks+=(--perms 0700 --tmpfs "$sshDir")
          for file in "$sshDir"/{config,known_hosts,authorized_keys,*.pub}; do
            [[ -f "$file" ]] || continue
            source=$(${pkgs.coreutils}/bin/realpath -e -- "$file")
            # Home Manager links its generated SSH config into the Nix store.
            [[ "$source" == "$file" || "$source" == /nix/store/* ]] || continue
            if [[ "$file" == "$sshDir/config" ]]; then
              exec {configFd}<"$source"
              masks+=(--perms 0600 --file "$configFd" "$file")
            else
              masks+=(--ro-bind "$source" "$file")
            fi
          done
          masks+=(--remount-ro "$sshDir")
        fi

        exec ${pkgs.bubblewrap}/bin/bwrap \
          --bind / / --dev-bind /dev /dev \
          "''${masks[@]}" -- ${lib.getExe' package command} "$@"
      '';
    in
      pkgs.symlinkJoin {
        name = "${package.pname}-sandboxed-${package.version}";
        paths = [launcher package];
        inherit (package) meta passthru version;
      };
  in {
    imports = with inputs.self.modules.homeManager; [
      opencode
      agent-skills
      codex
      copilot
      herdr
    ];

    _module.args = {
      agentCredentialDirs = credentialDirs ++ systemDirs ++ secretPatterns ++ privatePaths "opencode";
      agentDeniedPaths = deniedPaths;
    };
    programs.codex.package = sandbox pkgs.codex "codex";
    programs.opencode.package = sandbox pkgs.opencode "opencode";
    programs.github-copilot-cli.package = sandbox pkgs.github-copilot-cli "copilot";
    home.packages = [pkgs.slirp4netns];
  };
}
