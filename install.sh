#!/bin/bash
set -euo pipefail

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

# --- Steps ----------------------------------------------------------------

step_xdg() {
	make_dir \
		"$HOME/Projects" "$HOME/Programming" "$HOME/Uni" \
		"$DOWNLOADS" \
		"$XDG_DATA_HOME/fonts" \
		"$XDG_CONFIG_HOME/wget" \
		"$XDG_STATE_HOME" "$XDG_STATE_HOME/zsh" \
		"$XDG_CACHE_HOME/starship" "$XDG_CACHE_HOME/zsh" \
		"$XDG_CONFIG_HOME/alacritty" \
		"$XDG_CONFIG_HOME/i3" \
		"$XDG_CONFIG_HOME/git" \
		"$XDG_CONFIG_HOME/npm" \
		"$XDG_CONFIG_HOME/polybar" \
		"$XDG_CONFIG_HOME/picom" \
		"$XDG_CONFIG_HOME/tmux" \
		"$XDG_CONFIG_HOME/zsh"
}

step_system_update() {
	sudo apt-get update
	sudo apt-get upgrade -y
}

step_core_packages() {
	apt_install git neovim tmux curl wget unzip make gcc \
		eza ripgrep fd-find fzf zoxide jq stow bear sshfs xclip
}

step_desktop_packages() {
	apt_install i3 i3status i3lock dmenu rofi picom feh xinit \
		x11-xserver-utils lxappearance papirus-icon-theme \
		fonts-font-awesome fonts-jetbrains-mono fonts-firacode \
		nitrogen neofetch polybar light arandr \
		network-manager-gnome policykit-1-gnome xfce4-power-manager \
		gnome-tweaks vlc
}

step_audio() {
	apt_install pulseaudio pavucontrol alsa-utils playerctl pamixer
}

step_media_tools() {
	apt_install ffmpeg p7zip-full poppler-utils imagemagick
}

step_btop() {
	if have btop; then log_skip "btop already installed"; return; fi
	sudo snap install btop
}

step_starship() {
	if have starship; then log_skip "starship already installed"; return; fi
	curl -sS https://starship.rs/install.sh | sh -s -- --yes
}

step_dev_libs() {
	apt_install python3 cmake pkg-config \
		libfmt-dev libspdlog-dev nlohmann-json3-dev \
		libgrpc++-dev protobuf-compiler-grpc libssl-dev
}

step_ruby() {
	apt_install ruby-full
}

step_dotfiles() {
	clone_if_missing https://github.com/robert-ohurley/dotfiles.git "$HOME/dotfiles"
}

step_zsh() {
	apt_install zsh
	local zsh_path
	zsh_path=$(command -v zsh)
	if [ "$(getent passwd "$USER" | cut -d: -f7)" != "$zsh_path" ]; then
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

step_alacritty() {
	apt_install alacritty
}

step_tpm() {
	clone_if_missing https://github.com/tmux-plugins/tpm \
		"$XDG_CONFIG_HOME/tmux/plugins/tpm"
}

step_golang() {
	apt_install golang-go
}

step_nerd_fonts() {
	local marker="$XDG_DATA_HOME/fonts/${NERD_FONT_NAME}NerdFont-Regular.ttf"
	if compgen -G "$XDG_DATA_HOME/fonts/${NERD_FONT_NAME}*.ttf" >/dev/null; then
		log_skip "${NERD_FONT_NAME} Nerd Font already installed"
		return 0
	fi
	local zip="$DOWNLOADS/${NERD_FONT_NAME}.zip"
	curl -fL -o "$zip" \
		"https://github.com/ryanoasis/nerd-fonts/releases/download/v${NERD_FONT_VERSION}/${NERD_FONT_NAME}.zip"
	unzip -o "$zip" -d "$XDG_DATA_HOME/fonts/"
	fc-cache -f "$XDG_DATA_HOME/fonts"
	rm -f "$zip"
}

step_docker() {
	if ! have docker; then
		apt_install ca-certificates curl
		sudo install -m 0755 -d /etc/apt/keyrings
		sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg \
			-o /etc/apt/keyrings/docker.asc
		sudo chmod a+r /etc/apt/keyrings/docker.asc
		local codename
		codename=$(. /etc/os-release && echo "$VERSION_CODENAME")
		echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $codename stable" \
			| sudo tee /etc/apt/sources.list.d/docker.list >/dev/null
		sudo apt-get update
		apt_install docker-ce docker-ce-cli containerd.io \
			docker-buildx-plugin docker-compose-plugin
	else
		log_skip "docker already installed"
	fi
	if ! id -nG "$USER" | tr ' ' '\n' | grep -qx docker; then
		sudo usermod -aG docker "$USER"
		log_info "Added $USER to docker group — log out/in for it to take effect"
	fi
}

step_brave() {
	if have brave-browser; then log_skip "brave already installed"; return; fi
	sudo curl -fsSLo /usr/share/keyrings/brave-browser-archive-keyring.gpg \
		https://brave-browser-apt-release.s3.brave.com/brave-browser-archive-keyring.gpg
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
	local theme="$XDG_CONFIG_HOME/alacritty/catppuccin-mocha.toml"
	if [ -f "$theme" ]; then
		log_skip "alacritty theme already present"
		return 0
	fi
	curl -fL -o "$theme" \
		https://github.com/catppuccin/alacritty/raw/main/catppuccin-mocha.toml
}

step_git_config() {
	if [ -f "$HOME/dotfiles/config/git/.gitignore" ]; then
		git config --global core.excludesfile "$HOME/dotfiles/config/git/.gitignore"
	else
		log_warn "global gitignore not found in dotfiles, skipping"
	fi
}

step_langs() {
	apt_install maven build-essential python3-venv python3-pip
}

step_mise() {
	local mise_bin="$HOME/.local/bin/mise"
	if [ ! -x "$mise_bin" ] && ! have mise; then
		curl -fsSL https://mise.run | sh
	else
		log_skip "mise already installed"
	fi
	[ -x "$mise_bin" ] || mise_bin=$(command -v mise)
	"$mise_bin" use --global node@latest
}

step_lazydocker() {
	if have lazydocker || [ -x "$HOME/.local/bin/lazydocker" ]; then
		log_skip "lazydocker already installed"
		return
	fi
	curl -fsSL https://raw.githubusercontent.com/jesseduffield/lazydocker/master/scripts/install_update_linux.sh | bash
}

step_gh() {
	apt_install gh
}

step_cli_tools() {
	apt_install yt-dlp lnav redis-tools graphviz flatpak
}

step_net_tools() {
	echo "wireshark-common wireshark-common/install-setuid boolean true" \
		| sudo debconf-set-selections
	sudo DEBIAN_FRONTEND=noninteractive apt-get install -y nmap net-tools wireshark
	if ! id -nG "$USER" | tr ' ' '\n' | grep -qx wireshark; then
		sudo usermod -aG wireshark "$USER"
		log_info "Added $USER to wireshark group — log out/in for it to take effect"
	fi
}

step_tailscale() {
	if have tailscale; then log_skip "tailscale already installed"; return; fi
	curl -fsSL https://tailscale.com/install.sh | sh
}

step_gui_apps() {
	local gnome_pkg="chrome-gnome-shell"
	local ver
	ver=$(. /etc/os-release && echo "${VERSION_ID:-}")
	# chrome-gnome-shell was renamed to gnome-browser-connector on 23.10+
	case "$ver" in
		22.04|22.10|23.04) ;;
		*) gnome_pkg="gnome-browser-connector" ;;
	esac
	apt_install transmission-gtk chromium-browser "$gnome_pkg"
}

# --- Step registry --------------------------------------------------------

STEPS=(
	"xdg|Create XDG and project directories|step_xdg"
	"system|apt update + upgrade|step_system_update"
	"core|Core CLI tools (git, nvim, tmux, ripgrep, ...)|step_core_packages"
	"desktop|i3 + desktop environment packages|step_desktop_packages"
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
  --dry-run          Print what would run; install nothing
  --no-log           Disable logging to file
  --list             Print available steps and exit
  -h, --help         Show this help

Logs (unless --no-log/--dry-run):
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
		if [ "${DRY_RUN:-0}" = "1" ]; then
			log_err "whiptail not installed; --dry-run cannot install it. Try --dry-run --all instead."
			exit 1
		fi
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
RESUME=0
NO_LOG=0

while [ $# -gt 0 ]; do
	case "$1" in
		--all)       MODE="all"; shift ;;
		--only)      MODE="only";  SELECTED="${2:-}"; shift 2 ;;
		--skip)      MODE="skip";  EXCLUDED="${2:-}"; shift 2 ;;
		--list)      list_steps; exit 0 ;;
		--dry-run)   DRY_RUN=1; shift ;;
		--resume)    RESUME=1; shift ;;
		--no-log)    NO_LOG=1; shift ;;
		-h|--help)   usage; exit 0 ;;
		*) log_err "Unknown option: $1"; usage; exit 1 ;;
	esac
done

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

# --- Logging --------------------------------------------------------------
LOG_FILE=""
if [ "$NO_LOG" = "0" ] && [ "$DRY_RUN" = "0" ]; then
	mkdir -p "$XDG_CACHE_HOME/ubuntu-setup"
	LOG_FILE="$XDG_CACHE_HOME/ubuntu-setup/install-$(date +%Y%m%d-%H%M%S).log"
	exec > >(tee -a "$LOG_FILE") 2>&1
	log_info "Logging to $LOG_FILE"
fi

# --- Ubuntu version sanity check -----------------------------------------
UBUNTU_VER=$(. /etc/os-release && echo "${VERSION_ID:-unknown}")
case "$UBUNTU_VER" in
	22.04|24.04) log_info "Ubuntu $UBUNTU_VER (tested)" ;;
	*)           log_warn "Ubuntu $UBUNTU_VER is untested — script targets 22.04/24.04" ;;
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
	( while true; do sudo -n true 2>/dev/null; sleep 60; kill -0 "$$" 2>/dev/null || exit; done ) &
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
	[ -n "$LOG_FILE" ] && log_info "Log:     $LOG_FILE"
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
	local rc=$?
	if [ -n "$CURRENT_STEP" ]; then
		failed_steps+=("$CURRENT_STEP")
	fi
	log_err "Step '${CURRENT_STEP:-?}' failed at line $LINENO: $BASH_COMMAND"
	exit "$rc"
}
trap on_exit EXIT
trap on_err  ERR

# --- Run ------------------------------------------------------------------
sudo_keepalive_start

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
		log_info "(dry-run) $name — $desc"
		ran+=("$name")
		continue
	fi
	log_step "$name — $desc"
	CURRENT_STEP=$name
	"$fn"
	log_ok "$name"
	mark_done "$name"
	ran+=("$name")
done
CURRENT_STEP=""
