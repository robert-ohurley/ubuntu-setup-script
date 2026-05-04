# utils.sh — shared helpers for install.sh (sourced, not executed)

log_step() { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
log_info() { printf '\033[1;34m[INFO]\033[0m  %s\n' "$*"; }
log_ok()   { printf '\033[1;32m[OK]\033[0m    %s\n' "$*"; }
log_skip() { printf '\033[1;33m[SKIP]\033[0m  %s\n' "$*"; }
log_warn() { printf '\033[1;33m[WARN]\033[0m  %s\n' "$*" >&2; }
log_err()  { printf '\033[1;31m[ERR]\033[0m   %s\n' "$*" >&2; }

have() { command -v "$1" >/dev/null 2>&1; }

make_dir() {
	for d in "$@"; do
		[ -d "$d" ] || mkdir -p "$d"
	done
}

clone_if_missing() {
	local url=$1 dest=$2
	if [ -d "$dest/.git" ]; then
		log_skip "$dest already cloned"
		return 0
	fi
	git clone --depth=1 "$url" "$dest"
}

apt_install() {
	sudo apt-get install -y "$@"
}
