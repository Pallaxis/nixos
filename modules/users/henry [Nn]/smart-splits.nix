{
  flake.modules.homeManager.henry = {pkgs, ...}: let
    smart-splits-tmux = pkgs.tmuxPlugins.mkTmuxPlugin {
      pluginName = "smart-splits.nvim";
      version = "2.1.0";
      rtpFilePath = "smart-splits.tmux";

      src = pkgs.fetchFromGitHub {
        owner = "mrjones2014";
        repo = "smart-splits.nvim";
        rev = "v2.1.0";
        hash = "sha256-IuJNQT0bN68K5lnw0ixyU/heG8V1+zUwlvm0mNvvHOw=";
      };
    };
  in {
    programs.neovim.plugins = [pkgs.vimPlugins.smart-splits-nvim];
    programs.tmux.plugins = [
      {
        plugin = smart-splits-tmux;
        # Must be set before the plugin's run-shell runs (Home Manager emits
        # plugin extraConfig just before it), otherwise the wrapping
        # bindings are already installed. Any non-empty value disables wrap.
        extraConfig = "set -g @smart-splits_no_wrap '1'";
      }
    ];
  };
}
