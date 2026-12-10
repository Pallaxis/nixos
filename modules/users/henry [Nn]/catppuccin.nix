let
  username = "henry";
in {
  flake.modules.homeManager."${username}" = {
    catppuccin = {
      accent = "blue";
      flavor = "mocha";
      hyprlock.useDefaultConfig = false;
      zsh-syntax-highlighting.enable = false;
      thunderbird.profile = "${username}";
      tmux.extraConfig = ''
        set -g @catppuccin_window_status_style "rounded"
        set -ogq @catppuccin_window_text " #W"
        set -ogq @catppuccin_window_current_text " #W"
        # tmux's default `underscore` shows a stray 1px line through the rounded format
        set -g window-status-current-style default
        set -g status-left ""
        set -g status-right "#{?window_zoomed_flag,#[fg=#{@thm_mauve}]ZOOMED ,}#{E:@catppuccin_status_session}"
      '';
      # Neovim loads Catppuccin through its plugin config. Enabling this would add a second copy.
      nvim.enable = false;
    };
  };
}
