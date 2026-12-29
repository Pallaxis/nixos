# NixOS configurations and dotfiles

My NixOS configurations for three Hyprland machines and a homelab media server. Home Manager applies my dotfiles as part of each system rebuild.

Setting up a new machine? The [installation guide](docs/install.md) walks through a fresh UEFI install with your own account and encrypted storage. It also covers [installation over SSH](docs/install.md#remote-installation-from-an-existing-nixos-workstation).

## Hosts

| Host | NixOS profile | What the host adds |
| --- | --- | --- |
| [night](modules/hosts/night%20%5BN%5D/configuration.nix) | `system-desktop` | Hyprland, NVIDIA, Steam and controller support |
| [thinkpad](modules/hosts/thinkpad%20%5BN%5D/configuration.nix) | `system-desktop` | Hyprland, Bluetooth and work packages |
| [zombie](modules/hosts/zombie%20%5BN%5D/configuration.nix) | `system-desktop` | Hyprland and hybrid AMD/NVIDIA graphics |
| [homelab](modules/hosts/homelab%20%5BN%5D/configuration.nix) | `system-cli` | Nixflix media services, Blocky DNS and Moonlight |

The NixOS profiles build on each other in this order.

`system-minimal` → `system-default` → `system-cli` → `system-desktop`

For example, `system-default` imports Tailscale, so both CLI and desktop hosts inherit its SOPS-backed authentication. [Profile definitions](modules/system/system-types)

## How this repo fits together

`flake.nix` discovers files under `modules/` with `import-tree`. These files can contribute settings to the same named module (an *aspect*). For example, rebuilding with `.#zombie` selects `nixosConfigurations.zombie`. The host registration uses `mkNixos` to load the NixOS aspect named `zombie`. [Flake entry point](flake.nix) · [Host registration](modules/hosts/zombie%20%5BN%5D/flake-parts.nix)

```mermaid
flowchart TD
    host["zombie NixOS aspect"]
    host -->|system features from| system["configuration.nix"]
    host -->|user settings from| user["users/henry.nix"]
    system -->|imports| features["System features including Hyprland and NVIDIA"]
    user -->|imports| account["Henry's shared NixOS account"]
    account -->|loads| home["Henry's shared Home Manager settings"]
    user -->|adds for Henry| desktop["Home Manager desktop profile"]
```

To trace an editor setting, start with the host's user module. It imports Henry's account, which loads the Home Manager aspect named `henry`. The Neovim file defines settings on that same aspect, so they reach every host that imports the account. [Host user module](modules/hosts/zombie%20%5BN%5D/users/henry.nix) · [Shared account](modules/users/henry%20%5BNn%5D/configuration.nix) · [Neovim settings](modules/users/henry%20%5BNn%5D/neovim/neovim.nix)

## Agent sandbox

Codex, Copilot and OpenCode run in Bubblewrap. The checkout path selects
which files the agent can edit and which GitHub token its proxy can use.
See [profile permissions](docs/agent-sandbox.md#what-each-profile-can-access),
[GitHub authentication](docs/agent-sandbox.md#github-access) and
[SSH commit signing](docs/agent-sandbox.md#commit-signing).

## Where to edit

| To change… | Start here |
| --- | --- |
| Features or hardware for one machine | Its directory under [hosts](modules/hosts) |
| Settings shared across a class of machines | [System profiles](modules/system/system-types) |
| A program or background service | [Programs](modules/programs) or [services](modules/services) |
| Hyprland monitor and workspace layouts | The host-specific layouts in [hyprland.lua](modules/programs/hyprland%20%5BNn%5D/hyprland.lua) |
| Henry's shell, editor or dotfiles | [Henry's user modules](modules/users/henry%20%5BNn%5D) |
| The shared Btrfs disk layout | [Disko layout](modules/factory/disko%20%5BN%5D/btrfs-luks.nix) |

When adapting a desktop host for another user, check the login name in [Hyprland autologin](modules/programs/hyprland%20%5BNn%5D/autologin.nix). For secret-backed services, configure your own SOPS recipients and keep private age keys outside the checkout. [Encrypted secrets](secrets) · [Recipient rules](.sops.yaml)

## Restoring Vaultwarden on homelab

Henry's daily Restic job creates a private `vaultwarden.tar` using [Vaultwarden's SQLite backup procedure](https://github.com/dani-garcia/vaultwarden/wiki/Backing-up-your-vault). It includes the database, attachments, Sends, configuration and signing keys when present. The export uses homelab's passwordless sudo to run as `vaultwarden` and must fit in Henry's runtime directory.

1. As Henry, run `restic snapshots --host homelab`, then `restic ls SNAPSHOT_ID | grep vaultwarden.tar`. Choose a snapshot containing the archive and use the exact path it lists.
2. In a private recovery directory, run `umask 077`, then `restic dump SNAPSHOT_ID /run/user/1000/restic-backups-remoteBackup/vaultwarden.tar > vaultwarden.tar`, adjusting the path as needed. Extract with `tar -xf vaultwarden.tar` and check that `sqlite3 db.sqlite3 'PRAGMA integrity_check;'` returns `ok`.
3. Stop `vaultwarden.service`. Move the existing `/var/lib/vaultwarden` aside for rollback. Restore the archive into a fresh directory at that path with mode `0700` and recursive ownership `vaultwarden:vaultwarden`. Never mix an old SQLite WAL or SHM file with the restored database.
4. Start `vaultwarden.service`, verify login and an attachment download, then securely remove the temporary recovery files. Keep the rollback copy until satisfied.
