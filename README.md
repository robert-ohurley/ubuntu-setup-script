# ubuntu-setup-script

Personal Ubuntu workstation provisioner — installs an i3/alacritty desktop, dev tooling
(neovim, tmux, docker, go, mise, ruby), nerd fonts, brave, and stows dotfiles from
[robert-ohurley/dotfiles](https://github.com/robert-ohurley/dotfiles).

## Usage

```sh
./install.sh                  # interactive whiptail checklist (default: all on)
./install.sh --all            # run everything unattended
./install.sh --only core,zsh  # run only listed steps
./install.sh --skip docker    # run everything except listed steps
./install.sh --resume         # skip steps already completed in a prior run
./install.sh --dry-run        # preview what would run; install nothing
./install.sh --no-log         # disable log file
./install.sh --list           # show available steps
./install.sh --help
```

Steps are idempotent — re-running after a partial failure resumes cleanly.
Sudo is kept alive in the background, so you only enter your password once.

Logs land in `$XDG_CACHE_HOME/ubuntu-setup/install-<timestamp>.log`.
Resume state lives in `$XDG_CACHE_HOME/ubuntu-setup/done/<step>` —
`rm` an entry to force that step to run again under `--resume`.

## Checks

| Mode | Checks |
|---|---|
| `--dry-run` | `PKGS_<step>` resolve in this release's apt archive, `SNAPS_<step>` exist, `URLS_<step>` respond, `DEPS_<step>` are selected or already verified |
| `--verify` | `PKGS_<step>` are installed, then `verify_<step>` if defined |
| real run | `--verify`'s checks after each step. A step that fails them isn't marked done, and the run carries on and exits 1. |

Both check-only modes cover every step unless `--only`/`--skip` narrows them, and exit 1 on any failure.
A new step gets checked by adding its arrays and an optional `verify_<step>` next to it in `install.sh`.

## Pinned versions

Override via env vars:

```sh
NERD_FONT_NAME=FiraCode ./install.sh --only fonts
```

Defaults: see top of `install.sh`.
