let
  username = "henry";
in {
  flake.modules.homeManager."${username}" = {
    lib,
    pkgs,
    ...
  }: let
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
    programs.tmux = {
      plugins = with pkgs; [
        {
          plugin = smart-splits-tmux;
          # Must be set before the plugin's run-shell runs (Home Manager emits
          # plugin extraConfig just before it), otherwise the wrapping
          # bindings are already installed. Any non-empty value disables wrap.
          extraConfig = "set -g @smart-splits_no_wrap '1'";
        }
        tmuxPlugins.yank
      ];
      extraConfig = ''
        # General settings
        set -g prefix C-s
        set -g mouse on
        set -g exit-empty off
        set -g base-index 1
        set -g pane-base-index 1
        set-window-option -g pane-base-index 1
        set-option -g renumber-windows on
        set -g set-clipboard on
        set -g default-terminal "tmux-256color"
        set -ag terminal-overrides ",xterm-256color:RGB"
        set-option -g status-position bottom
        set-option -g history-limit 10000
        set-option -g detach-on-destroy off
        # Fixes nvim long esc wait time
        set -sg escape-time 10
        # Command prompt fix, not sure why it broke
        set-option -g message-style "width=95%,align=left,fill=#181825"
        # On launch will use correct envar (provided its a new pane)
        set -ag update-environment "HYPRLAND_INSTANCE_SIGNATURE"

        # <C-b> r to reload config quickly
        unbind r
        bind r source-file ~/.config/tmux/tmux.conf

        # Set vi-mode
        set-window-option -g mode-keys vi

        bind C-t popup -E "~/.config/tmux/scripts/popup.sh"
        # Rofi to create or switch to session
        bind C-n run-shell "~/.config/tmux/scripts/new-session.sh"

        # Vim keybindings (stop at pane edges instead of wrapping)
        bind h if -F '#{?pane_at_left,0,1}' 'select-pane -L'
        bind j if -F '#{?pane_at_bottom,0,1}' 'select-pane -D'
        bind k if -F '#{?pane_at_top,0,1}' 'select-pane -U'
        bind l if -F '#{?pane_at_right,0,1}' 'select-pane -R'
        # Binds for arrow key layer
        bind Left if -F '#{?pane_at_left,0,1}' 'select-pane -L'
        bind Down if -F '#{?pane_at_bottom,0,1}' 'select-pane -D'
        bind Up if -F '#{?pane_at_top,0,1}' 'select-pane -U'
        bind Right if -F '#{?pane_at_right,0,1}' 'select-pane -R'
        # 1 indexed session list
        bind s choose-tree -ZsK '#{?#{e|<:#{line},9},#{e|+:1,#{line}},#{?#{e|<:#{line},35},M-#{a:#{e|+:97,#{e|-:#{line},9}}},}}'

        # Tmux select text binds
        bind -T copy-mode-vi v send-keys -X begin-selection
        bind -T copy-mode-vi C-v send-keys -X rectangle-toggle \; send-keys -X begin-selection
        bind -T copy-mode-vi y send-keys -X copy-selection-and-cancel
        #bind -T copy-mode-vi y send -X copy-pipe "wl-copy" \; display-message "Copied"
        bind -T copy-mode-vi Enter send -X copy-selection
        bind -T copy-mode-vi y send -X copy-selection \; display-message "Copied"
        bind -T copy-mode-vi MouseDragEnd1Pane send-keys -X copy-selection-no-clear

        # Ctrl+Alt vim keys to switch windows
        bind -n C-M-k previous-window
        bind -n C-M-j next-window

        # Bind Alt+1 through Alt+9 to switch to respective windows
        bind -n M-1 select-window -t 1
        bind -n M-2 select-window -t 2
        bind -n M-3 select-window -t 3
        bind -n M-4 select-window -t 4
        bind -n M-5 select-window -t 5
        bind -n M-6 select-window -t 6
        bind -n M-7 select-window -t 7
        bind -n M-8 select-window -t 8
        bind -n M-9 select-window -t 9

        # Opens new panes in the current directory
        bind '"' split-window -v -c "#{pane_current_path}"
        bind % split-window -h -c "#{pane_current_path}"

        # Creates new windows based on current path
        unbind c
        bind c new-window -c "#{pane_current_path}"
      '';
    };
    programs.zsh.initContent = lib.mkOrder 500 ''
      # Make general or attach to it if it's already running
      if [[ -z "$TMUX" && -n "$DISPLAY" ]]; then
        if [[ -z $(tmux list-sessions) ]]; then
          exec tmux new-session -s general
        elif [[ -z $(tmux list-clients) ]]; then
          exec tmux new-session -A -s general
        fi
      fi
    '';
  };
}
