{
  flake.modules.homeManager.notes = {
    config,
    pkgs,
    ...
  }: let
    notes = pkgs.writeShellApplication {
      name = "notes";
      runtimeInputs = [
        pkgs.coreutils
        pkgs.findutils
        pkgs.fuzzel
        config.programs.foot.package
        config.programs.neovim.finalPackage
        config.wayland.windowManager.hyprland.package
      ];
      text = ''
        notes_dir="$HOME/docs/notes"
        mkdir -p -- "$notes_dir"

        timestamp=$(date --iso-8601=seconds)
        default_note="$timestamp.md"

        # The first row lets Enter accept the timestamp shown in the placeholder.
        selection=$(
          {
            printf '%s\0' "$default_note"
            find "$notes_dir" -mindepth 1 -maxdepth 1 -type f ! -name "$default_note" -printf '%f\0' |
              LC_ALL=C sort -zr
          } | fuzzel --dmenu0 --no-sort --width 60 --prompt 'Notes: ' --placeholder "$timestamp"
        ) || exit 0

        case "$selection" in
          *'/'*|*$'\n'*|.|..)
            printf 'Enter a single filename.\n' >&2
            exit 1
            ;;
          "") selection=$default_note ;;
        esac

        if [[ ! -f "$notes_dir/$selection" && "$selection" != *.md ]]; then
          selection+=.md
        fi

        hyprctl -q eval '
          local active = hl.get_active_special_workspace()
          local scratchpad = hl.get_workspace("special")
          if not active or not scratchpad or active.name ~= scratchpad.name then
            hl.dispatch(hl.dsp.workspace.toggle_special({ "special" }))
          end
        '

        # Drop the workspace token inherited from the picker launch.
        unset HL_INITIAL_WORKSPACE_TOKEN
        exec foot nvim -- "$notes_dir/$selection"
      '';
    };
  in {
    home.packages = [notes];
  };
}
