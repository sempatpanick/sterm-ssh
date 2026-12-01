# STerm SSH — Native Pure-Rust SSH & SFTP Client (macOS & Windows)

STerm SSH is a clean-room, local-first desktop SSH & SFTP client built **100% in Rust** with **GPUI** (hardware-accelerated native UI), **russh**, **russh-sftp**, and optional zero-knowledge end-to-end encrypted (E2EE) cross-platform sync. Zero Node.js, zero Electron, zero WebView.

## Features

### Hosts and SSH connections

- Open a saved host in SSH or SFTP. For a one-off SSH session, enter `user@host:port` in the command palette or fill in the Quick Connect form. You can save the host to the vault later.
- Search hosts in a table or card grid, filter by group or tag, and launch favorites or recent connections. Clone profiles, add notes and startup commands, and check TCP latency to your servers.
- Organize hosts in nested groups. Inherit a username, credential, jump host, proxy, terminal theme, keepalive interval, or log highlight terms. The host editor shows where each effective setting comes from.
- Discover hosts and keys in `~/.ssh` on unlock, including hosts from OpenSSH `Include` files. Select individual hosts to import from a config file, or export saved hosts in OpenSSH config format.
- Authenticate with a password, an Ed25519, RSA, or ECDSA private key, an OpenSSH certificate, a local SSH agent, or multi-prompt keyboard-interactive authentication (PAM and 2FA). Agent authentication supports OpenSSH and, on Windows, Pageant.
- Connect through multiple bastions with ProxyJump, use a SOCKS5 or HTTP CONNECT proxy, and enable SSH agent forwarding per host. Verify SHA-256 host key fingerprints on first use and review the previous fingerprint if a key changes.
- Configure keepalives, reconnect manually or automatically with exponential backoff, retry a rejected password, and rekey a live SSH session. Failed SSH and SFTP connections offer a redacted diagnostic report with the failing stage and bastion hop when applicable.

### Terminal and workspaces

- Run SSH sessions and local shells side by side. Reorder tabs, nest and resize horizontal or vertical splits, and broadcast input to connected panes in a workspace. Production, staging, and development hosts have distinct color markers. Multiline paste previews list the targets when broadcasting or pasting into a production pane.
- Save a named split layout and reopen it from the command palette. Optional session restore reopens workspace tabs, split layouts, and local shell directories after relaunch and vault unlock.
- Search VT100/ANSI terminal output and scrollback with `Ctrl/Cmd+F`, jump between matches, or return to live output. Scrollback reflows when you resize a pane. Double-click a word or triple-click a line to select it, and open detected URLs or OSC 8 hyperlinks with `Ctrl+Click`.
- Highlight configured terms in terminal output or record an ANSI-stripped session transcript to a `.log` file.
- With shell integration, jump to the previous or next prompt, see a command’s reported exit status, and copy its output. Bash and PowerShell hooks are included. [Shell integration setup](#learn-commands-from-your-shell)
- Open the command palette with `Ctrl/Cmd+K` to find hosts, open tabs, saved workspaces, tunnels, pinned snippets, and app actions. Use `Ctrl/Cmd+1` through `9` to switch tabs. Open `Ctrl/Cmd+/` to view shortcuts, rebind actions, or restore the defaults.

### Snippets and command history

- Create, label, search, edit, and pin commands in the Snippets library. Use `{{variable}}` placeholders to prompt for values before running a snippet in the active terminal.
- With shell integration, STerm learns eligible commands after they succeed. As you type, or when you press `Ctrl/Cmd+Space`, suggestions combine saved snippets, learned history, and starter commands. Ranking accounts for the current host, pins, and how often and recently you used a command. Insert a suggestion for editing or run it directly.

### SFTP file manager

- Browse local and remote folders in two panes, or connect each pane to a different server to copy files and folders between hosts. Use multiple reorderable SFTP tabs, search the host picker, enter paths directly, and show or hide dotfiles.
- Open a terminal in the folder you’re browsing, or open the docked SFTP drawer on a live SSH connection. The drawer can follow directory changes when the remote shell reports its working directory via OSC 7.
- Bookmark a local and remote folder together for a host. Use **Compare** on the current pair or a bookmark to preview files directly inside the two folders by size and modification time, then upload or download selected differences.
- Transfer folders recursively, select multiple entries for batch upload or download, drag files between panes, or drop files from the OS to upload. Individual file uploads and downloads prompt before overwriting an existing file.
- Track transfer progress, speed, and estimated time remaining. Retry an interrupted file upload or download on the original server and account. STerm checks that the partial destination matches the start of the source before resuming.
- Create remote folders, rename or delete entries, and change permissions with an octal mode or an owner/group/other permissions grid. Edit remote text inline or open a file in an external editor and upload changes on save.

### Port forwarding

- Create local (`-L`), remote (`-R`), or dynamic SOCKS5 (`-D`) tunnels. Choose the SSH host, bind address and port, and destination where applicable.
- Start and stop tunnels independently or start them automatically when connecting to a host. STerm can reuse an SSH session or open a dedicated connection. The tunnel list shows active connections and bytes transferred.

### Keychain, vault, and sync

- Create a local vault and use it offline. STerm encrypts vault records in SQLite with AES-256-GCM and uses Argon2id and HKDF-SHA256 for key derivation. Export or restore a portable, passphrase-protected `.sterm-vault` backup.
- Search and manage saved credentials, see how many hosts reference each one, import key and certificate files, or generate an Ed25519 key pair. Copy a public key or deploy it to a host’s `~/.ssh/authorized_keys`. Inspect local agent identities, copy their fingerprints, and review or revoke trusted server keys.
- Unlock with the master password or enable OS keychain quick unlock with optional Windows Hello or Touch ID verification. Lock the vault manually, after a configurable idle period, or when STerm detects a wake from sleep.
- Sync hosts, groups, credentials, known hosts, commands, and tunnel definitions across devices with end-to-end encryption. Create an account from an existing offline vault or sign in and merge. Sync manually or automatically, see conflict counts, change the account master password, or delete the account. [Self-host the sync server](#optional-self-hosted-e2ee-sync-server)

### Settings

Preferences save automatically. Open **Settings** in the vault sidebar to find these four tabs.

| Tab | What you can do |
| --- | --- |
| Appearance & GUI | Choose light or dark mode and an accent color. Toggle animations, compact table rows, the collapsed sidebar, and automatic import from `~/.ssh` on unlock. |
| Terminal & SSH | Preview seven color schemes and adjust the monospace font, size, line height, and cursor shape (bar, block, or underline). Set SSH keepalives, automatic reconnect, session restore, and keyboard shortcuts. |
| Account & Sync | Set the sync server URL, create an account, or sign in and merge a local vault. Check the vault ID and last sync time, sync manually or automatically, lock the vault, sign out, change the master password, or delete the account. |
| Vault & Backup | Export and restore encrypted backups, configure OS keychain and biometric unlock, and set idle and sleep locking. View vault inventory and active tunnel counts, or import and export OpenSSH config files. |

## Terminal and SFTP workflows

- **Connection details** on failed SSH or SFTP connections show the failing stage and bastion hop when applicable. **Copy redacted report** copies those details without hostnames, credentials, or raw server messages.
- **Compare** in SFTP or next to a bookmark previews the files directly inside both folders by size and modification time. Select rows and choose upload or download to apply changes in one direction.
- **Group defaults** include a jump host, proxy URL, terminal theme, keepalive interval, and comma-separated log highlights. Open a host editor to see the saved effective values and their sources. A blank host keepalive inherits the group's value, and zero disables keepalives.
- **Previous prompt**, **Next prompt**, and **Copy command output** use shell integration marks. Navigation shows the exit status when the shell supplies it. Output boundaries are most accurate when the integration supplies the command-output marker.

## Learn commands from your shell

STerm saves eligible commands you type into **Snippets → Learned Command History** after the shell reports exit status zero. Start typing the command again or press `Ctrl+Space` for suggestions. Commands that fail, canceled input, and lines starting with a space are skipped.

Command learning needs shell integration on the machine where the shell runs. For SSH, that means the remote host. You can use existing [OSC 133 shell integration](https://wezterm.org/shell-integration.html), or load one of the included hooks after your usual prompt setup:

- **Bash** — Run `source /path/to/sterm/scripts/shell-integration/bash.sh`. To enable it for future sessions, add that line to the interactive startup file for your shell, such as `~/.bashrc`.
- **PowerShell** — Run `. 'C:\path\to\sterm\scripts\shell-integration\powershell.ps1'`. Add that line to `$PROFILE` to enable it for future sessions.

Load one integration per shell. A shell that does not report exit status can still use saved snippets and suggestions.

## Development

### Prerequisites
- Rust stable toolchain (`rustup`, `cargo`)
- **Windows**: Visual Studio C++ Build Tools (MSVC)
- **macOS**: Xcode Command Line Tools (`xcode-select --install`)

### Run Locally
```bash
cargo run -p sterm-gpui
```

### Run Tests & Clippy
```bash
cargo test --workspace
cargo clippy --workspace --all-targets -- -D warnings
```

### Build Native Release Binary
```bash
cargo build --release -p sterm-gpui
```
Cross-platform GitHub Actions release builds for Windows (`x86_64-pc-windows-msvc`) and macOS (`aarch64-apple-darwin` & `x86_64-apple-darwin`) are preconfigured in [`.github/workflows/release.yml`](.github/workflows/release.yml).

### Optional Self-Hosted E2EE Sync Server
```bash
cargo run --release --package sterm-sync-server
# or via Docker:
docker build -f server/sync-server/Dockerfile -t sterm-sync-server .
docker run -p 8787:8787 -v sterm-data:/data -e STERM_JWT_SECRET="strong-random-secret" sterm-sync-server
```
