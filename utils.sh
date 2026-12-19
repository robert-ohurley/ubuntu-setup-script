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

# --- Checks (used by --dry-run and verification) ----------------------------

# A virtual name (p7zip-full -> 7zip, dmenu -> suckless-tools on 26.04) is
# never in dpkg, so fall back to asking apt whether installing it would do
# anything. The slow path only runs for names dpkg doesn't know.
pkg_installed() {
	dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -x 'install ok installed' >/dev/null && return 0
	local sim
	sim=$(apt-get install -s -qq --no-install-recommends "$1" 2>/dev/null) || return 1
	! grep -q '^Inst ' <<<"$sim"
}

# Resolvable from this machine's apt lists. Simulation needs no root.
apt_available() {
	apt-get install -s -qq --no-install-recommends "$1" >/dev/null 2>&1
}

# bin_exists NAME [FALLBACK_PATH...]: on PATH or at one of the given paths.
# The fallbacks cover installs into dirs a non-login shell may not have on PATH.
bin_exists() {
	local b=$1 p
	shift
	have "$b" && return 0
	for p in "$@"; do [ -x "$p" ] && return 0; done
	return 1
}

# Membership as recorded in /etc/group, not the current session's groups.
in_group() {
	getent group "$1" | cut -d: -f4 | tr ',' '\n' | grep -x "$USER" >/dev/null
}

# curl: a 1-byte range GET, since some hosts refuse HEAD (mise.run: 405) and
# this avoids pulling the whole nerd font zip. wget (stock 26.04 has no curl)
# can't do ranges, so it tries HEAD first and only GETs when that's refused.
url_ok() {
	if have curl; then
		curl -fsSL --max-time 20 -r 0-0 -o /dev/null "$1"
	else
		wget -q --spider --timeout=20 "$1" || wget -q -O /dev/null --timeout=60 "$1"
	fi
}
