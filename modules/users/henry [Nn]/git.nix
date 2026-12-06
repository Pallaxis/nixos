let
  username = "henry";
in {
  flake.modules.homeManager."${username}" = {
    programs.git = {
      enable = true;
      settings = {
        user.name = "Henry Paradise";
        user.email = "henryparadise@outlook.co.nz";

        diff.tool = "nvimdiff";

        difftool.nvimdiff.cmd = "nvim -c 'DiffviewOpen $LOCAL..$REMOTE'";

        merge.conflictStyle = "zdiff3";
      };
    };
  };
}
