{
  flake.modules.homeManager.henry = {
    programs.gh.enable = true;

    programs.git = {
      enable = true;
      settings = {
        user.name = "Henry Paradise";
        user.email = "henryparadise@outlook.co.nz";
        user.signingKey = "~/.ssh/id_ed25519.pub";
        gpg.format = "ssh";
        commit.gpgSign = true;

        diff.tool = "nvimdiff";

        difftool.nvimdiff.cmd = "nvim -c 'DiffviewOpen $LOCAL..$REMOTE'";

        merge.conflictStyle = "zdiff3";
      };
    };
  };
}
