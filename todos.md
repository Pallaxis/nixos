# Hyprland

- [ ] Restore `Super + Shift + F` to pin the focused window. The `windowpin` helper is missing.
- [ ] Restore `Super + Alt + W` to open the wallpaper picker. The `select-wp` helper is missing.
- [ ] Restore `Super + Shift + /` to show a keyboard shortcut cheatsheet in Foot. Replace the missing `keybindings` script and old shell variables.

# Networking and security

- [ ] Restore Syncthing's incoming TCP 22000 and UDP 21027/22000 rules on trusted LAN interfaces. Check discovery and direct connections on all four hosts.
- [ ] Review ThinkPad work SSH host patterns. Find a way to verify reprovisioned devices without permanently disabling host key checks for root logins.

# Quickshell

- [ ] Show mute status alongside the volume percentage in the bar and guard middle-click when no audio sink is available.

# Homelab

- [ ] Revisit the Radarr rebuild failure before re-enabling Nixflix. Check qBittorrent's password hash, CSRF and host header settings, declare the missing SABnzbd and Usenet secrets if needed, and update the README.
- [ ] Design a new automatic update service specifically for homelab.

# Nix

- [ ] Figure out how to use mkHomeManager for a standalone Home Manager configuration.

# Low priority

- [ ] Update Neovim's custom LuaSnip snippets for dendritic Nix and fix the disabled loader and mismatched snippets path.
