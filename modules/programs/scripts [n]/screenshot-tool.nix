{
  flake.modules.homeManager.screenshot-tool = {pkgs, ...}: let
    screenshot-tool = pkgs.writeShellApplication {
      name = "screenshot-tool";
      runtimeInputs = [pkgs.grimblast];
      text = ''
        show_usage() {
          echo "Usage: screenshot-tool [command]"
          echo ""
          echo "Commands:"
          echo "  freeze-area               Copy a frozen selection"
          echo "  freeze-area-save          Copy and save a frozen selection"
          echo "  copy-focused-monitor      Copy the focused monitor"
          echo "  copy-all-monitors         Copy all monitors"
          echo "  help                      Show this help message"
          echo ""
        }

        # Main command dispatcher
        case "''${1:-}" in
          freeze-area)
            grimblast --freeze copy area
            ;;
          freeze-area-save)
            mkdir -p "$HOME/media/screenshots/"
            grimblast --freeze copysave area "$HOME/media/screenshots/screenshot-$(date +%F_%H-%M-%S).png"
            ;;
          copy-focused-monitor)
            grimblast copy output
            ;;
          copy-all-monitors)
            grimblast copy screen
            ;;
          help|--help|-h|"")
            show_usage
            ;;
          *)
            echo "Unknown command: $1" >&2
            echo "" >&2
            show_usage >&2
            exit 1
            ;;
        esac
      '';
    };
  in {
    home.packages = [screenshot-tool];
  };
}
