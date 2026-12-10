{
  flake.modules.homeManager.codex = {pkgs, ...}: let
    checkNixosConfig = pkgs.writeShellApplication {
      name = "check-nixos-config";
      runtimeInputs = [pkgs.coreutils pkgs.nix];
      text = ''
        if [[ $# != 1 || ! $1 =~ ^[a-zA-Z0-9][a-zA-Z0-9-]*$ ]]; then
          printf 'Usage: check-nixos-config <host>\n' >&2
          exit 2
        fi

        cd "$HOME/.nixos"
        source_cache="''${XDG_CACHE_HOME:-$HOME/.cache}/nix"
        eval_cache=$(mktemp -d /tmp/codex-nix-eval.XXXXXXXX)
        trap 'rm -rf -- "$eval_cache"' EXIT
        mkdir "$eval_cache/nix"
        cp -a --reflink=auto -- \
          "$source_cache/fetcher-cache-v4.sqlite" \
          "$source_cache/tarball-cache-v2" \
          "$eval_cache/nix/"

        XDG_CACHE_HOME="$eval_cache" nix \
          --extra-experimental-features read-only-local-store \
          --store 'local?read-only=true' \
          eval --read-only --offline --no-update-lock-file \
          --option allow-unsafe-native-code-during-evaluation false \
          --raw ".#nixosConfigurations.$1.config.system.build.toplevel.drvPath"
      '';
    };
  in {
    home.packages = [pkgs.bubblewrap checkNixosConfig];

    home.file.".codex/AGENTS.md".text = ''
      ## NixOS configuration validation

      For routine validation in `~/.nixos`, run `check-nixos-config <host>` inside
      the current sandbox for each affected host. Use the flake output name as
      `<host>`. The check uses cached inputs and evaluates the system derivation.
      Git-backed flake evaluation excludes untracked files.

      If the helper is unavailable or the sandboxed check is blocked by missing
      cached inputs, store outputs, or permissions, run `nix-instantiate --parse`
      on the changed Nix files and report why evaluation was blocked. Request a
      build, activation, or sandbox escalation only if the user explicitly asks
      for it.
    '';

    programs.codex = {
      enable = true;
    };
  };
}
