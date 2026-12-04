<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/NixOS/nixos-artwork/master/logo/nix-snowflake-white.svg">
  <img src="https://raw.githubusercontent.com/NixOS/nixos-artwork/master/logo/nix-snowflake-colours.svg" width="96" alt="NixOS">
</picture>

# NixOS on WSL

**One command. Windows to a themed, flake-based NixOS, start to finish.**

[![check](https://github.com/aethctl/NixOS-on-WSL/actions/workflows/check.yml/badge.svg)](https://github.com/aethctl/NixOS-on-WSL/actions/workflows/check.yml)
![NixOS 26.05](https://img.shields.io/badge/NixOS-26.05-18181b?logo=nixos&logoColor=white)
![Windows 10/11](https://img.shields.io/badge/Windows-10%20%7C%2011-18181b)
![License GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-18181b)

</div>

---

## Install

Open **PowerShell** (no admin needed) and run:

```powershell
irm https://raw.githubusercontent.com/aethctl/NixOS-on-WSL/main/install.ps1 | iex
```

`irm` is PowerShell's built-in curl. From **cmd**, the same with curl itself:

```bat
curl -fsSL https://raw.githubusercontent.com/aethctl/NixOS-on-WSL/main/install.ps1 -o "%TEMP%\nixos-on-wsl.ps1" && powershell -ExecutionPolicy Bypass -File "%TEMP%\nixos-on-wsl.ps1"
```

It asks four questions (user name, hostname, git name and email), shows what it will do, and does the rest.
Nothing is overwritten without a copy being kept, and running it again updates instead of reinstalling.

```
    \\  \\ //       NixOS on WSL
   ==\\__\\/ //     one command, start to finish
     //   \\//
  ==//     //==     github.com/aethctl/NixOS-on-WSL
   //\\___//
  // /\\  \\==
    // \\  \\

  ✓  Checking Windows  build 26300 · WSL 3.0.5

    distro     NixOS  C:\Users\you\AppData\Local\WSL\NixOS
    user       you
    hostname   nixos
    git        You <you@example.com>
    ssh        ssh nixos  port 2222, 1 Windows key(s)
    signing    every commit, with the Windows ssh-agent key
    dev tools  direnv, podman, distrobox, act, gh
    terminal   Windows Terminal profile, as default
    background starts when opened

  ›  Enter to start, e to change, q to quit

  ✓  Fetching the configuration  aethctl/NixOS-on-WSL@main
  ✓  Downloading NixOS-WSL  2605.7.2  551 MB, verified
  ✓  Installing NixOS  C:\Users\you\AppData\Local\WSL\NixOS
  ✓  Placing the configuration in /etc/nixos
  ✓  Building NixOS
  ✓  Linking /etc/nixos to the repository
  ✓  Starting the new system  signed in as you
  ✓  Theming Windows Terminal  NixOS Mono, default profile
  ✓  Adding ssh config  ssh nixos

  ✓  NixOS is ready
```

## What you get

| | |
| --- | --- |
| **WSL** | Installed if it is missing (one permission prompt; if Windows needs a restart, setup carries on by itself after you sign in). |
| **NixOS** | The latest [NixOS-WSL](https://github.com/nix-community/NixOS-WSL) release, checked against its SHA-256, on a sparse disk that gives space back to Windows. |
| **A flake** | `/etc/nixos` is a clone of this repo, pinned by `flake.lock` and owned by you, so editing it needs no `sudo`. Your own values live in `local.nix`, which never leaves your machine. |
| **Shell** | zsh with suggestions and monochrome highlighting, a [starship](https://starship.rs) prompt, `eza`/`bat`, and a [fastfetch](https://github.com/fastfetch-cli/fastfetch) greeting that picks the largest layout that fits the window. |
| **Terminal** | A *NixOS Mono* scheme, acrylic, JetBrainsMono Nerd Font and padding, set as Windows Terminal's default profile. It goes in through a [fragment](https://learn.microsoft.com/windows/terminal/json-fragment-extensions), so your `settings.json` stays as it was. |
| **SSH** | `ssh nixos` from Windows on port 2222, keys only (your Windows `~/.ssh/*.pub`), with the `Host` entry written for you. |
| **Signed commits** | When the Windows ssh-agent holds a key, Linux reaches it through [wsl2-ssh-agent](https://github.com/mame/wsl2-ssh-agent). Every commit and tag is signed, and pushes use the same key. The private half never leaves Windows. |
| **Dev tools** | direnv + nix-direnv (`use flake`), podman as `docker`, distrobox, act, gh, cachix, nixd, nixfmt, and `~/dev` on the fast Linux disk. |

## Day to day

| Command | Does |
| --- | --- |
| `rebuild` | Apply `/etc/nixos` after editing it. |
| `update` | Newer packages: move `flake.lock` forward, then rebuild. |
| `upgrade` | Newer configuration: pull this repo into `/etc/nixos`, then rebuild. |
| `nixconf` | `cd /etc/nixos`. |
| `fetch` | The greeting again. |

## Make it yours

```
/etc/nixos
├── flake.nix            inputs (nixpkgs, NixOS-WSL) and the system
├── settings.nix         every setting, with its default
├── local.nix            your values (written by the installer, never committed)
├── configuration.nix    WSL, user, Nix, git, base packages
└── modules
    ├── shell.nix        zsh, aliases
    ├── starship.nix     prompt
    ├── fastfetch.nix    greeting
    ├── ssh.nix          SSH server
    └── dev.nix          direnv, podman, signing
```

- **Add a package:** `packages = [ "nodejs" "python3" ];` in `local.nix`, then `rebuild`.
- **Turn something off:** `ssh.enable = false;` or `dev = false;` in `local.nix`.
- **Bigger changes:** edit the modules. `/etc/nixos` is a git checkout, so commit them, or fork this repo and point the installer at your fork with `-Repo you/NixOS-on-WSL`.

## Options

Run a saved copy (`.\install.ps1 -Name NixOS-dev`), or pass options to the one-liner:

```powershell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/aethctl/NixOS-on-WSL/main/install.ps1))) -Name NixOS-dev -Yes
```

| Option | Default | |
| --- | --- | --- |
| `-Name` | `NixOS` | WSL distribution name. Install several side by side. |
| `-User` | your Windows user name | Linux user. |
| `-Hostname` | `nixos` | Also the `ssh` host and the flake's configuration name. |
| `-Location` | `%LOCALAPPDATA%\WSL\<Name>` | Where the virtual disk lives. |
| `-SshPort` | `2222` | WSL distributions share one network, so give each its own port. |
| `-Yes` | | Take every default and ask nothing. |
| `-NoSsh` · `-NoDev` | | Leave out the SSH server or the dev tools. |
| `-NoTerminal` · `-NoDefault` | | Leave Windows Terminal alone, or theme it without making NixOS the default. |
| `-KeepAlive` | | Start NixOS hidden at sign-in, so `ssh nixos` always answers. |
| `-WslFile` | | Use a `nixos.wsl` you already downloaded. |
| `-Repo` · `-Ref` · `-Source` | `aethctl/NixOS-on-WSL` · `main` | Install from a fork, a branch, or a local checkout. |

## Updating, reinstalling, removing

- **Run the installer again** on an installed distribution: it keeps your `local.nix`, pulls the newest configuration and switches to it.
- **Remove it:** `wsl --unregister NixOS` deletes the distribution and everything in it. Then delete
  `%LOCALAPPDATA%\Microsoft\Windows Terminal\Fragments\NixOS-on-WSL` and, if you used `-KeepAlive`, the
  *NixOS (keep running)* shortcut in `shell:startup`.

## Troubleshooting

| | |
| --- | --- |
| *WSL will not install, or "virtualisation is not enabled"* | Turn on SVM (AMD) or VT-x (Intel) in your firmware settings, then run the command again. |
| *Something failed* | The installer names the step and shows its last lines; the full log is in `%LOCALAPPDATA%\NixOS-on-WSL\logs`. Running it again carries on. |
| *Icons show as boxes* | Open a new Windows Terminal window: a font installed while it was open appears after a restart. |
| *Commits fail to sign* | The Windows ssh-agent must be running with your key added (`Get-Service ssh-agent`, `ssh-add`). Add the key to GitHub as a [Signing key](https://github.com/settings/ssh/new) so they show as verified. |

## Credits

Built on [NixOS-WSL](https://github.com/nix-community/NixOS-WSL) by nix-community.
Font: [JetBrainsMono Nerd Font](https://www.nerdfonts.com). Agent bridge: [wsl2-ssh-agent](https://github.com/mame/wsl2-ssh-agent).

Licensed under the [GPL-3.0](LICENSE).
