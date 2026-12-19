#!/bin/bash
# -E so the ERR trap also fires inside step functions; without it a failing
# step exits with no error line and never lands in failed_steps.
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/utils.sh"

# --- Pinned versions (override via env) -----------------------------------
NERD_FONT_VERSION="${NERD_FONT_VERSION:-3.2.0}"
NERD_FONT_NAME="${NERD_FONT_NAME:-JetBrainsMono}"

# --- XDG ------------------------------------------------------------------
export XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
export XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
export XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"

DOWNLOADS="$HOME/Downloads"

OS_VERSION=$(. /etc/os-release && echo "${VERSION_ID:-unknown}")
OS_CODENAME=$(. /etc/os-release && echo "${VERSION_CODENAME:-}")

# --- Step data --------------------------------------------------------------
# Keyed by step name. A step installs from these; --dry-run and verification
# read the same lists.
#   PKGS_<step>   apt packages from the stock Ubuntu archive
#   SNAPS_<step>  snaps
#   URLS_<step>   downloads the step needs
#   DEPS_<step>   steps that must be selected or already done

XDG_DIRS=(
	"$HOME/Projects" "$HOME/Programming" "$HOME/Uni"
	"$DOWNLOADS"
	"$XDG_DATA_HOME/fonts"
	"$XDG_CONFIG_HOME/wget"
	"$XDG_STATE_HOME" "$XDG_STATE_HOME/zsh"
	"$XDG_CACHE_HOME/starship" "$XDG_CACHE_HOME/zsh"
	"$XDG_CONFIG_HOME/alacritty"
	"$XDG_CONFIG_HOME/i3"
	"$XDG_CONFIG_HOME/git"
	"$XDG_CONFIG_HOME/npm"
	"$XDG_CONFIG_HOME/polybar"
	"$XDG_CONFIG_HOME/picom"
	"$XDG_CONFIG_HOME/tmux"
	"$XDG_CONFIG_HOME/zsh"
)

PKGS_core=(git neovim tmux curl wget unzip make gcc
	eza ripgrep fd-find fzf zoxide jq stow bear sshfs xclip)
PKGS_desktop=(i3 i3status i3lock dmenu rofi picom feh xinit
	x11-xserver-utils lxappearance papirus-icon-theme
	fonts-font-awesome fonts-jetbrains-mono fonts-firacode
	polybar light arandr autorandr xinput
	network-manager-gnome policykit-1-gnome xfce4-power-manager
	gnome-tweaks vlc)
PKGS_audio=(pulseaudio pavucontrol alsa-utils playerctl pamixer)
PKGS_media=(ffmpeg p7zip-full poppler-utils imagemagick)
PKGS_devlibs=(python3 cmake pkg-config
	libfmt-dev libspdlog-dev nlohmann-json3-dev
	libgrpc++-dev protobuf-compiler-grpc libssl-dev)
PKGS_langs=(maven build-essential python3-venv python3-pip)
PKGS_ruby=(ruby-full)
PKGS_zsh=(zsh)
PKGS_alacritty=(alacritty)
PKGS_go=(golang-go)
PKGS_gh=(gh)
PKGS_cli=(yt-dlp lnav redis-tools graphviz flatpak)
PKGS_net=(nmap net-tools wireshark)
# chrome-gnome-shell was renamed to gnome-browser-connector on 23.10+
case "$OS_VERSION" in
	22.04|22.10|23.04) PKGS_gui=(transmission-gtk chromium-browser chrome-gnome-shell) ;;
	*)                 PKGS_gui=(transmission-gtk chromium-browser gnome-browser-connector) ;;
esac

# From third-party repos the step adds, so not checkable before it runs.
DOCKER_PKGS=(docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin)

SNAPS_btop=(btop)

DOTFILES_URL=https://github.com/robert-ohurley/dotfiles.git
TPM_URL=https://github.com/tmux-plugins/tpm
NERD_FONT_URL="https://github.com/ryanoasis/nerd-fonts/releases/download/v${NERD_FONT_VERSION}/${NERD_FONT_NAME}.zip"
STARSHIP_URL=https://starship.rs/install.sh
MISE_URL=https://mise.run
LAZYDOCKER_URL=https://raw.githubusercontent.com/jesseduffield/lazydocker/master/scripts/install_update_linux.sh
TAILSCALE_URL=https://tailscale.com/install.sh
DOCKER_GPG_URL=https://download.docker.com/linux/ubuntu/gpg
BRAVE_KEY_URL=https://brave-browser-apt-release.s3.brave.com/brave-browser-archive-keyring.gpg
THEME_URL=https://github.com/catppuccin/alacritty/raw/main/catppuccin-mocha.toml
THEME_FILE="$XDG_CONFIG_HOME/alacritty/catppuccin-mocha.toml"
# Outside dotfiles/config so stow doesn't link it into ~/.config.
WALLPAPER_SRC="$HOME/dotfiles/wallpapers/wallpaper.jpg"
WALLPAPER_DEST="$HOME/Pictures/Wallpapers/wallpaper.jpg"

URLS_dotfiles=("${DOTFILES_URL%.git}")
URLS_tpm=("$TPM_URL")
URLS_fonts=("$NERD_FONT_URL")
URLS_starship=("$STARSHIP_URL")
URLS_mise=("$MISE_URL")
URLS_lazydocker=("$LAZYDOCKER_URL")
# Release files catch a new Ubuntu codename the vendor doesn't publish for yet.
URLS_docker=("$DOCKER_GPG_URL" "https://download.docker.com/linux/ubuntu/dists/${OS_CODENAME}/InRelease")
URLS_tailscale=("$TAILSCALE_URL" "https://pkgs.tailscale.com/stable/ubuntu/${OS_CODENAME}.noarmor.gpg")
URLS_brave=("$BRAVE_KEY_URL" "https://brave-browser-apt-release.s3.brave.com/dists/stable/InRelease")
URLS_theme=("$THEME_URL")

DEPS_dotfiles=(core)
DEPS_tpm=(core)
DEPS_fonts=(core)
DEPS_starship=(core)
DEPS_mise=(core)
DEPS_lazydocker=(core)
DEPS_tailscale=(core)
DEPS_brave=(core)
DEPS_theme=(core xdg)
DEPS_stow=(core dotfiles)
DEPS_tmuxplugins=(tpm stow)
DEPS_gitconfig=(dotfiles)
DEPS_wallpaper=(dotfiles)

# step_list PREFIX STEP: print array PREFIX_STEP one item per line, or nothing.
step_list() {
	local var="$1_$2"
	declare -p "$var" >/dev/null 2>&1 || return 0
	local -n ref=$var
	printf '%s\n' "${ref[@]}"
}

# Resolved, so /bin/zsh and /usr/bin/zsh compare equal on merged-usr systems.
login_shell_is_zsh() {
	have zsh && [ "$(realpath "$(getent passwd "$USER" | cut -d: -f7)")" = "$(realpath "$(command -v zsh)")" ]
}

mise_bin() {
	if [ -x "$HOME/.local/bin/mise" ]; then echo "$HOME/.local/bin/mise"; else command -v mise; fi
}

# --- Steps ----------------------------------------------------------------

step_xdg() {
	make_dir "${XDG_DIRS[@]}"
}

step_system_update() {
	sudo apt-get update
	sudo apt-get upgrade -y
}

step_core_packages()    { apt_install "${PKGS_core[@]}"; }
step_desktop_packages() { apt_install "${PKGS_desktop[@]}"; }
step_audio()            { apt_install "${PKGS_audio[@]}"; }
step_media_tools()      { apt_install "${PKGS_media[@]}"; }
step_dev_libs()         { apt_install "${PKGS_devlibs[@]}"; }
step_langs()            { apt_install "${PKGS_langs[@]}"; }
step_ruby()             { apt_install "${PKGS_ruby[@]}"; }
step_alacritty()        { apt_install "${PKGS_alacritty[@]}"; }
step_golang()           { apt_install "${PKGS_go[@]}"; }
step_gh()               { apt_install "${PKGS_gh[@]}"; }
step_cli_tools()        { apt_install "${PKGS_cli[@]}"; }
step_gui_apps()         { apt_install "${PKGS_gui[@]}"; }

step_btop() {
	if have btop; then log_skip "btop already installed"; return; fi
	sudo snap install "${SNAPS_btop[@]}"
}

step_starship() {
	if have starship; then log_skip "starship already installed"; return; fi
	curl -sS "$STARSHIP_URL" | sh -s -- --yes
}

step_dotfiles() {
	clone_if_missing "$DOTFILES_URL" "$HOME/dotfiles"
}

step_zsh() {
	apt_install "${PKGS_zsh[@]}"
	local zsh_path
	zsh_path=$(command -v zsh)
	if ! login_shell_is_zsh; then
		sudo chsh -s "$zsh_path" "$USER"
	else
		log_skip "default shell already zsh"
	fi
	if ! grep -qF 'exec /bin/zsh -l' "$HOME/.bashrc" 2>/dev/null; then
		cat >> "$HOME/.bashrc" <<'EOF'
if [ "${ZSH_VERSION:-unset}" = "unset" ] ; then
	export SHELL=/bin/zsh
	exec /bin/zsh -l
fi
EOF
	fi
	if ! sudo grep -q 'ZDOTDIR' /etc/zsh/zshenv 2>/dev/null; then
		echo "export ZDOTDIR=\"$XDG_CONFIG_HOME\"/zsh" | sudo tee -a /etc/zsh/zshenv >/dev/null
	fi
}

step_tpm() {
	clone_if_missing "$TPM_URL" "$XDG_CONFIG_HOME/tmux/plugins/tpm"
}

step_nerd_fonts() {
	if compgen -G "$XDG_DATA_HOME/fonts/${NERD_FONT_NAME}*.ttf" >/dev/null; then
		log_skip "${NERD_FONT_NAME} Nerd Font already installed"
		return 0
	fi
	local zip="$DOWNLOADS/${NERD_FONT_NAME}.zip"
	curl -fL -o "$zip" "$NERD_FONT_URL"
	unzip -o "$zip" -d "$XDG_DATA_HOME/fonts/"
	fc-cache -f "$XDG_DATA_HOME/fonts"
	rm -f "$zip"
}

step_docker() {
	if ! have docker; then
		apt_install ca-certificates curl
		sudo install -m 0755 -d /etc/apt/keyrings
		sudo curl -fsSL "$DOCKER_GPG_URL" -o /etc/apt/keyrings/docker.asc
		sudo chmod a+r /etc/apt/keyrings/docker.asc
		echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $OS_CODENAME stable" \
			| sudo tee /etc/apt/sources.list.d/docker.list >/dev/null
		sudo apt-get update
		apt_install "${DOCKER_PKGS[@]}"
	else
		log_skip "docker already installed"
	fi
	if ! in_group docker; then
		sudo usermod -aG docker "$USER"
		log_info "Added $USER to docker group — log out/in for it to take effect"
	fi
}

step_brave() {
	if have brave-browser; then log_skip "brave already installed"; return; fi
	sudo curl -fsSLo /usr/share/keyrings/brave-browser-archive-keyring.gpg "$BRAVE_KEY_URL"
	echo "deb [signed-by=/usr/share/keyrings/brave-browser-archive-keyring.gpg] https://brave-browser-apt-release.s3.brave.com/ stable main" \
		| sudo tee /etc/apt/sources.list.d/brave-browser-release.list >/dev/null
	sudo apt-get update
	apt_install brave-browser
}

step_stow() {
	if [ ! -d "$HOME/dotfiles/config" ]; then
		log_warn "$HOME/dotfiles/config not found — run the dotfiles step first"
		return 1
	fi
	(cd "$HOME/dotfiles" && stow -v -t "$HOME/.config" config)
}

step_tmux_plugins() {
	local installer="$XDG_CONFIG_HOME/tmux/plugins/tpm/bin/install_plugins"
	if [ ! -x "$installer" ]; then
		log_warn "TPM installer not found at $installer — run the tpm step first"
		return 1
	fi
	if [ ! -f "$XDG_CONFIG_HOME/tmux/tmux.conf" ]; then
		log_warn "tmux.conf not found in $XDG_CONFIG_HOME/tmux — run the stow step first"
		return 1
	fi
	"$installer"
}

step_alacritty_theme() {
	if [ -f "$THEME_FILE" ]; then
		log_skip "alacritty theme already present"
		return 0
	fi
	curl -fL -o "$THEME_FILE" "$THEME_URL"
}

# Copied, not moved: moving would delete it from the dotfiles working tree.
# An existing wallpaper is left alone.
step_wallpaper() {
	if [ -f "$WALLPAPER_DEST" ]; then
		log_skip "$WALLPAPER_DEST already present"
		return 0
	fi
	if [ ! -f "$WALLPAPER_SRC" ]; then
		log_warn "$WALLPAPER_SRC not found — run the dotfiles step first"
		return 1
	fi
	make_dir "$(dirname "$WALLPAPER_DEST")"
	cp "$WALLPAPER_SRC" "$WALLPAPER_DEST"
}

step_git_config() {
	if [ -f "$HOME/dotfiles/config/git/.gitignore" ]; then
		git config --global core.excludesfile "$HOME/dotfiles/config/git/.gitignore"
	else
		log_warn "global gitignore not found in dotfiles, skipping"
	fi
}

step_mise() {
	local m
	if m=$(mise_bin); then
		log_skip "mise already installed"
	else
		curl -fsSL "$MISE_URL" | sh
		m="$HOME/.local/bin/mise"
	fi
	"$m" use --global node@latest
}

step_lazydocker() {
	if bin_exists lazydocker "$HOME/.local/bin/lazydocker"; then
		log_skip "lazydocker already installed"
		return
	fi
	curl -fsSL "$LAZYDOCKER_URL" | bash
}

step_net_tools() {
	echo "wireshark-common wireshark-common/install-setuid boolean true" \
		| sudo debconf-set-selections
	sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "${PKGS_net[@]}"
	if ! in_group wireshark; then
		sudo usermod -aG wireshark "$USER"
		log_info "Added $USER to wireshark group — log out/in for it to take effect"
	fi
}

step_tailscale() {
	if have tailscale; then log_skip "tailscale already installed"; return; fi
	curl -fsSL "$TAILSCALE_URL" | sh
}

# --- Verification -----------------------------------------------------------
# run_verify checks PKGS_<step> are installed, then calls verify_<step> if it
# exists. Each failed check appends a reason to V_ERRS.

V_ERRS=()
vcheck() {
	local msg=$1
	shift
	"$@" >/dev/null 2>&1 || V_ERRS+=("$msg")
}

verify_xdg() {
	local d
	for d in "${XDG_DIRS[@]}"; do vcheck "missing $d" test -d "$d"; done
}

verify_btop()       { vcheck "btop not found" bin_exists btop /snap/bin/btop; }
verify_starship()   { vcheck "starship not found" bin_exists starship /usr/local/bin/starship; }
verify_dotfiles()   { vcheck "$HOME/dotfiles is not a git clone" test -d "$HOME/dotfiles/.git"; }
verify_tpm()        { vcheck "TPM not cloned" test -x "$XDG_CONFIG_HOME/tmux/plugins/tpm/bin/install_plugins"; }
verify_lazydocker() { vcheck "lazydocker not found" bin_exists lazydocker "$HOME/.local/bin/lazydocker"; }
verify_tailscale()  { vcheck "tailscale not found" have tailscale; }
verify_brave()      { vcheck "package brave-browser not installed" pkg_installed brave-browser; }
verify_net()        { vcheck "$USER not in wireshark group" in_group wireshark; }
verify_theme()      { vcheck "$THEME_FILE missing" test -s "$THEME_FILE"; }
verify_wallpaper()  { vcheck "$WALLPAPER_DEST missing" test -s "$WALLPAPER_DEST"; }

verify_zsh() {
	vcheck "login shell is not zsh" login_shell_is_zsh
	vcheck "ZDOTDIR not set in /etc/zsh/zshenv" grep -q ZDOTDIR /etc/zsh/zshenv
	vcheck "~/.bashrc does not exec zsh" grep -qF 'exec /bin/zsh -l' "$HOME/.bashrc"
}

mise_has_node() { local m; m=$(mise_bin) && "$m" which node; }
verify_mise() {
	vcheck "mise not found" mise_bin
	vcheck "mise has no node installed" mise_has_node
}

font_installed() { fc-list : family | grep -iF "$NERD_FONT_NAME Nerd Font" >/dev/null; }
verify_fonts() { vcheck "$NERD_FONT_NAME Nerd Font not known to fontconfig" font_installed; }

verify_docker() {
	local p
	for p in "${DOCKER_PKGS[@]}"; do vcheck "package $p not installed" pkg_installed "$p"; done
	vcheck "$USER not in docker group" in_group docker
}

gitconfig_ok() { [ "$(git config --global core.excludesfile)" = "$HOME/dotfiles/config/git/.gitignore" ]; }
verify_gitconfig() { vcheck "core.excludesfile not pointing at dotfiles" gitconfig_ok; }

# Paths stow skips by default (relative to the package root).
stow_ignored() {
	case "/$1" in
		*/.git/*|*/.gitignore|*/.gitmodules|*~|/README*|/LICENSE*|/COPYING*|/.stow-local-ignore) return 0 ;;
	esac
	return 1
}

# Every file in the stow package must resolve to itself from ~/.config,
# whether stow linked the file or folded a whole directory.
verify_stow() {
	local src="$HOME/dotfiles/config" f rel missing=()
	if [ ! -d "$src" ]; then V_ERRS+=("$src not found"); return; fi
	while IFS= read -r -d '' f; do
		rel=${f#"$src"/}
		stow_ignored "$rel" && continue
		[ "$(realpath -m "$HOME/.config/$rel")" = "$(realpath -m "$f")" ] || missing+=("$rel")
	done < <(find "$src" -name .git -prune -o \( -type f -o -type l \) -print0)
	if [ ${#missing[@]} -gt 0 ]; then
		V_ERRS+=("${#missing[@]} file(s) not linked into ~/.config, e.g. ${missing[*]:0:3}")
	fi
}

# Plugin names from `set -g @plugin 'owner/repo'` lines.
tmux_plugins() {
	sed -nE "s/^[[:space:]]*set(-option)?[[:space:]]+-g[[:space:]]+@plugin[[:space:]]+['\"]([^'\"]+)['\"].*/\2/p" "$1"
}
verify_tmuxplugins() {
	local conf="$XDG_CONFIG_HOME/tmux/tmux.conf" plugin
	if [ ! -f "$conf" ]; then V_ERRS+=("$conf not found"); return; fi
	while IFS= read -r plugin; do
		plugin=${plugin%%#*}
		plugin=${plugin##*/}
		plugin=${plugin%.git}
		vcheck "tmux plugin $plugin not installed" test -d "$XDG_CONFIG_HOME/tmux/plugins/$plugin"
	done < <(tmux_plugins "$conf")
}

# Returns 0 if every check passes, 1 if any fails, 2 if the step has no checks.
run_verify() {
	local name=$1 pkg checked=0
	V_ERRS=()
	while IFS= read -r pkg; do
		[ -n "$pkg" ] || continue
		checked=1
		vcheck "package $pkg not installed" pkg_installed "$pkg"
	done < <(step_list PKGS "$name")
	if declare -F "verify_$name" >/dev/null; then
		checked=1
		"verify_$name"
	fi
	[ "$checked" = 1 ] || return 2
	[ ${#V_ERRS[@]} -eq 0 ]
}

print_verrs() {
	local e
	for e in "${V_ERRS[@]}"; do printf '        %s\n' "$e" >&2; done
}

# --- Dry-run preflight ------------------------------------------------------

PREFLIGHT_PROBLEMS=0

preflight_step() {
	local name=$1 item problems=() state="would run"
	while IFS= read -r item; do
		[ -n "$item" ] || continue
		apt_available "$item" || problems+=("apt: $item not available")
	done < <(step_list PKGS "$name")
	while IFS= read -r item; do
		[ -n "$item" ] || continue
		have snap || { problems+=("snap: snapd not installed"); break; }
		snap info "$item" >/dev/null 2>&1 || problems+=("snap: $item not available")
	done < <(step_list SNAPS "$name")
	while IFS= read -r item; do
		[ -n "$item" ] || continue
		url_ok "$item" || problems+=("url: $item unreachable")
	done < <(step_list URLS "$name")
	while IFS= read -r item; do
		[ -n "$item" ] || continue
		[ -n "${WANT[$item]:-}" ] || run_verify "$item" \
			|| problems+=("needs step '$item' (not selected and not already done)")
	done < <(step_list DEPS "$name")
	run_verify "$name" && state="would run (already satisfied)"

	if [ ${#problems[@]} -eq 0 ]; then
		log_ok "$name: $state"
	else
		log_err "$name: $state, ${#problems[@]} problem(s)"
		printf '        %s\n' "${problems[@]}" >&2
		PREFLIGHT_PROBLEMS=$((PREFLIGHT_PROBLEMS + ${#problems[@]}))
	fi
}

# --- Step registry --------------------------------------------------------

STEPS=(
	"xdg|Create XDG and project directories|step_xdg"
	"system|apt update + upgrade|step_system_update"
	"core|Core CLI tools (git, nvim, tmux, ripgrep, ...)|step_core_packages"
	"desktop|i3 + desktop packages (polybar, rofi, feh, autorandr, ...)|step_desktop_packages"
	"audio|Audio stack (pulseaudio, alsa, ...)|step_audio"
	"media|Media tools (ffmpeg, 7zip, imagemagick, ...)|step_media_tools"
	"btop|btop system monitor (snap)|step_btop"
	"starship|Starship prompt|step_starship"
	"devlibs|C++ dev libraries (fmt, spdlog, grpc, ...)|step_dev_libs"
	"langs|Languages/build (maven, build-essential, python3-pip/venv)|step_langs"
	"ruby|Ruby (ruby-full)|step_ruby"
	"dotfiles|Clone dotfiles repo|step_dotfiles"
	"zsh|Zsh + default shell + ZDOTDIR|step_zsh"
	"alacritty|Alacritty terminal (apt)|step_alacritty"
	"mise|mise + global Node (latest)|step_mise"
	"tpm|tmux plugin manager|step_tpm"
	"go|Go (apt golang-go)|step_golang"
	"fonts|$NERD_FONT_NAME Nerd Font v$NERD_FONT_VERSION|step_nerd_fonts"
	"docker|Docker CE + add user to docker group|step_docker"
	"lazydocker|lazydocker TUI for docker|step_lazydocker"
	"brave|Brave browser|step_brave"
	"gui|GUI apps (transmission-gtk, chromium, gnome-browser-connector)|step_gui_apps"
	"gh|GitHub CLI|step_gh"
	"cli|CLI tools (yt-dlp, lnav, redis-tools, graphviz, flatpak)|step_cli_tools"
	"net|Network tools (nmap, net-tools, wireshark)|step_net_tools"
	"tailscale|Tailscale VPN (official installer)|step_tailscale"
	"stow|Stow dotfiles into ~/.config|step_stow"
	"tmuxplugins|Install all TPM plugins from tmux.conf|step_tmux_plugins"
	"theme|Alacritty Catppuccin theme|step_alacritty_theme"
	"wallpaper|Copy wallpaper from dotfiles to ~/Pictures/Wallpapers|step_wallpaper"
	"gitconfig|Global git excludesfile|step_git_config"
)

step_name() { echo "$1" | cut -d'|' -f1; }
step_desc() { echo "$1" | cut -d'|' -f2; }
step_func() { echo "$1" | cut -d'|' -f3; }

# --- CLI ------------------------------------------------------------------

usage() {
	cat <<EOF
Usage: $0 [OPTIONS]

Run with no flags to pick steps interactively (whiptail checkbox UI).

Options:
  --all              Run all steps non-interactively
  --only a,b,c       Run only these steps (comma-separated)
  --skip a,b,c       Run all steps except these
  --resume           Skip steps already completed in a prior run
  --dry-run          Check packages, URLs and step deps; install nothing
  --verify           Check what's already installed; install nothing
  --no-log           Disable logging to file
  --list             Print available steps and exit
  -h, --help         Show this help

--dry-run and --verify cover all steps unless --only/--skip narrows them,
and exit 1 if any check fails.

Logs (unless --no-log/--dry-run/--verify):
  \$XDG_CACHE_HOME/ubuntu-setup/install-<timestamp>.log

Pinned versions (override via env):
  NERD_FONT_VERSION=$NERD_FONT_VERSION
  NERD_FONT_NAME=$NERD_FONT_NAME
EOF
}

list_steps() {
	printf "%-12s  %s\n" "NAME" "DESCRIPTION"
	printf "%-12s  %s\n" "----" "-----------"
	for s in "${STEPS[@]}"; do
		printf "%-12s  %s\n" "$(step_name "$s")" "$(step_desc "$s")"
	done
}

pick_steps_interactive() {
	if ! have whiptail; then
		log_info "installing whiptail for the picker..."
		sudo apt-get update -qq
		sudo apt-get install -y whiptail
	fi
	local args=()
	for s in "${STEPS[@]}"; do
		args+=("$(step_name "$s")" "$(step_desc "$s")" "ON")
	done
	whiptail --title "Ubuntu Setup" \
		--checklist "SPACE to toggle, ENTER to confirm" \
		25 78 16 \
		"${args[@]}" 3>&1 1>&2 2>&3
}

valid_names() {
	local valid=""
	for s in "${STEPS[@]}"; do valid+="$(step_name "$s") "; done
	echo "$valid"
}

is_valid_name() {
	local needle=$1
	for n in $(valid_names); do [ "$n" = "$needle" ] && return 0; done
	return 1
}

# --- Main -----------------------------------------------------------------

MODE="interactive"
SELECTED=""
EXCLUDED=""
DRY_RUN=0
VERIFY_ONLY=0
RESUME=0
NO_LOG=0

while [ $# -gt 0 ]; do
	case "$1" in
		--all)       MODE="all"; shift ;;
		--only)      MODE="only";  SELECTED="${2:-}"; shift 2 ;;
		--skip)      MODE="skip";  EXCLUDED="${2:-}"; shift 2 ;;
		--list)      list_steps; exit 0 ;;
		--dry-run)   DRY_RUN=1; shift ;;
		--verify)    VERIFY_ONLY=1; shift ;;
		--resume)    RESUME=1; shift ;;
		--no-log)    NO_LOG=1; shift ;;
		-h|--help)   usage; exit 0 ;;
		*) log_err "Unknown option: $1"; usage; exit 1 ;;
	esac
done

if [ "$MODE" = "interactive" ] && { [ "$DRY_RUN" = 1 ] || [ "$VERIFY_ONLY" = 1 ]; }; then
	MODE="all"
fi

# --- Build WANT set (do this before logging/trap so a cancel exits clean) -
declare -A WANT=()
case "$MODE" in
	all)
		for s in "${STEPS[@]}"; do WANT["$(step_name "$s")"]=1; done
		;;
	only)
		IFS=',' read -ra picks <<<"$SELECTED"
		for p in "${picks[@]}"; do
			is_valid_name "$p" || { log_err "unknown step: $p"; exit 1; }
			WANT["$p"]=1
		done
		;;
	skip)
		for s in "${STEPS[@]}"; do WANT["$(step_name "$s")"]=1; done
		IFS=',' read -ra excludes <<<"$EXCLUDED"
		for e in "${excludes[@]}"; do
			is_valid_name "$e" || { log_err "unknown step: $e"; exit 1; }
			unset 'WANT[$e]'
		done
		;;
	interactive)
		chosen=$(pick_steps_interactive) || { log_info "cancelled"; exit 0; }
		eval "set -- $chosen"
		for p in "$@"; do WANT["$p"]=1; done
		;;
esac

# --- Verify-only mode -------------------------------------------------------
if [ "$VERIFY_ONLY" = 1 ]; then
	bad=()
	for s in "${STEPS[@]}"; do
		name=$(step_name "$s")
		[ -n "${WANT[$name]:-}" ] || continue
		rc=0
		run_verify "$name" || rc=$?
		case $rc in
			0) log_ok "$name" ;;
			2) log_skip "$name (no checks)" ;;
			*) log_err "$name"; print_verrs; bad+=("$name") ;;
		esac
	done
	if [ ${#bad[@]} -gt 0 ]; then
		echo
		log_err "Not verified: ${bad[*]}"
		exit 1
	fi
	exit 0
fi

# --- Logging --------------------------------------------------------------
LOG_FILE=""
if [ "$NO_LOG" = "0" ] && [ "$DRY_RUN" = "0" ]; then
	mkdir -p "$XDG_CACHE_HOME/ubuntu-setup"
	LOG_FILE="$XDG_CACHE_HOME/ubuntu-setup/install-$(date +%Y%m%d-%H%M%S).log"
	exec > >(tee -a "$LOG_FILE") 2>&1
	log_info "Logging to $LOG_FILE"
fi

# --- Ubuntu version sanity check -----------------------------------------
case "$OS_VERSION" in
	22.04|24.04) log_info "Ubuntu $OS_VERSION (tested)" ;;
	*)           log_warn "Ubuntu $OS_VERSION is untested — script targets 22.04/24.04" ;;
esac

# --- State file (for --resume) -------------------------------------------
STATE_DIR="$XDG_CACHE_HOME/ubuntu-setup/done"
if [ "$DRY_RUN" = "0" ]; then mkdir -p "$STATE_DIR"; fi
mark_done() {
	[ "$DRY_RUN" = "1" ] && return 0
	touch "$STATE_DIR/$1"
}
is_done() { [ -f "$STATE_DIR/$1" ]; }

# --- sudo keep-alive ------------------------------------------------------
KEEPALIVE_PID=""
sudo_keepalive_start() {
	[ "$DRY_RUN" = "1" ] && return
	sudo -v || { log_err "sudo authentication required"; exit 1; }
	( while true; do sudo -n true 2>/dev/null || true; sleep 60; kill -0 "$$" 2>/dev/null || exit; done ) &
	KEEPALIVE_PID=$!
}
sudo_keepalive_stop() {
	[ -n "$KEEPALIVE_PID" ] && kill "$KEEPALIVE_PID" 2>/dev/null || true
}

# --- Trap setup -----------------------------------------------------------
declare -a ran=() skipped=() failed_steps=()
CURRENT_STEP=""

print_summary() {
	echo
	log_info "Ran:     ${ran[*]:-(none)}"
	log_info "Skipped: ${skipped[*]:-(none)}"
	if [ ${#failed_steps[@]} -gt 0 ]; then
		log_err "Failed:  ${failed_steps[*]}"
	fi
	if [ -n "$LOG_FILE" ]; then log_info "Log:     $LOG_FILE"; fi
}

on_exit() {
	local rc=$?
	sudo_keepalive_stop
	print_summary
	if [ "$rc" -eq 0 ] && [ ${#failed_steps[@]} -eq 0 ] && [ "$DRY_RUN" = "0" ] && [ ${#ran[@]} -gt 0 ]; then
		log_info "Done. If zsh/docker/wireshark steps ran, log out and back in for shell + group changes to apply."
	fi
	exit $rc
}
on_err() {
	local rc=$? line=${BASH_LINENO[0]}
	if [ -n "$CURRENT_STEP" ]; then
		failed_steps+=("$CURRENT_STEP")
	fi
	log_err "Step '${CURRENT_STEP:-?}' failed at line $line: $BASH_COMMAND"
	exit "$rc"
}
trap on_exit EXIT
trap on_err  ERR

# --- Run ------------------------------------------------------------------
sudo_keepalive_start

if [ "$DRY_RUN" = "1" ] && ! compgen -G "/var/lib/apt/lists/*_Packages" >/dev/null; then
	log_warn "apt lists are empty; package checks will all fail until 'sudo apt-get update' runs"
fi

for s in "${STEPS[@]}"; do
	name=$(step_name "$s")
	desc=$(step_desc "$s")
	fn=$(step_func "$s")
	if [ -z "${WANT[$name]:-}" ]; then
		skipped+=("$name")
		continue
	fi
	if [ "$RESUME" = "1" ] && is_done "$name"; then
		log_skip "$name (already completed in a prior run)"
		skipped+=("$name")
		continue
	fi
	if [ "$DRY_RUN" = "1" ]; then
		preflight_step "$name"
		ran+=("$name")
		continue
	fi
	log_step "$name — $desc"
	CURRENT_STEP=$name
	"$fn"
	CURRENT_STEP=""
	hash -r
	rc=0
	run_verify "$name" || rc=$?
	case $rc in
		0) log_ok "$name (verified)" ;;
		2) log_ok "$name" ;;
		*)
			log_err "$name ran but failed verification:"
			print_verrs
			failed_steps+=("$name")
			continue
			;;
	esac
	mark_done "$name"
	ran+=("$name")
done

if [ "$DRY_RUN" = "1" ] && [ "$PREFLIGHT_PROBLEMS" -gt 0 ]; then
	echo
	log_err "Preflight found $PREFLIGHT_PROBLEMS problem(s)"
	exit 1
fi
if [ ${#failed_steps[@]} -gt 0 ]; then
	exit 1
fi
