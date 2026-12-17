{
  flake.modules.homeManager.henry = {
    config,
    lib,
    pkgs,
    ...
  }: let
    signingKey = "${config.xdg.configHome}/git/signing-key.pub";
  in {
    programs.gh.enable = true;

    # Git needs a real copy because coding agents cannot follow links into ~/.ssh.
    home.activation.copyGitSigningKey = lib.hm.dag.entryAfter ["linkGeneration"] ''
      if [[ -f "$HOME/.ssh/id_ed25519.pub" ]]; then
        run ${pkgs.coreutils}/bin/install -DCm 0644 "$HOME/.ssh/id_ed25519.pub" "${signingKey}"
      fi
    '';

    programs.git = {
      enable = true;
      settings = {
        user.name = "Henry Paradise";
        user.email = "henryparadise@outlook.co.nz";
        user.signingKey = signingKey;
        gpg.format = "ssh";
        commit.gpgSign = true;

        diff.tool = "nvimdiff";

        difftool.nvimdiff.cmd = ''nvim -d "$LOCAL" "$REMOTE"'';

        merge.conflictStyle = "zdiff3";
      };
    };
  };
}
