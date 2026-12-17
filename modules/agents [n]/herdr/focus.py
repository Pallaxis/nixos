"""Enable directional focus in Herdr's installed desktop panels."""
import json
from pathlib import Path
import sys

mods = Path(sys.argv[1])
for name in ("sheet-side", "files", "changes"):
    folder = mods / name
    main = folder / "main.js"
    manifest = folder / "mod.json"
    if not main.exists() or not manifest.exists():
        continue
    source = main.read_text()
    metadata = json.loads(manifest.read_text())
    if "class NavigablePanel" not in source:
        if metadata.get("focusable"):
            continue
        if source.count("export default class ") != 1:
            raise ValueError(f"Unexpected Herdr panel format in {main}")
        source = source.replace("export default class ", "const OriginalPanel = class ")
        main.write_text(source + """
import { nextCommand as panelCommand } from "herdr";

export default class NavigablePanel extends OriginalPanel {
  init(options, cx) {
    super.init(options, cx);
    this.panelFocus = this.handle ?? cx.focus_handle();
    cx.spawn(async (cx) => {
      for (;;) {
        if (await panelCommand() === "focus") {
          this.panelFocus.focus();
          cx.notify();
        }
      }
    });
  }

  render(cx) {
    const root = super.render(cx).track_focus(this.panelFocus);
    if (this.panelFocus.is_focused()) root.border_1().border_color(theme().accent);
    return root;
  }
}
""")
    if not metadata.get("focusable"):
        metadata["focusable"] = True
        manifest.write_text(json.dumps(metadata) + "\n")
