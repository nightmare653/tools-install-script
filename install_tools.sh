#!/usr/bin/env bash
set -euo pipefail

# ReconEngine bootstrap installer
# - Supports Ubuntu/Debian (apt), RHEL/CentOS/Fedora (dnf/yum), Arch (pacman), macOS (brew)
# - Installs Go/Python/Ruby/Node/Rust if missing
# - Installs tools if not already on PATH
# - Safe to re-run: skips things already present

# ---------- Utilities ----------
bold() { printf "\033[1m%s\033[0m\n" "$*"; }
info() { printf "  • %s\n" "$*"; }
ok()   { printf "  ✓ %s\n" "$*"; }
warn() { printf "  ⚠ %s\n" "$*"; }
err()  { printf "  ✗ %s\n" "$*" >&2; }

SUDO=""
if command -v sudo >/dev/null 2>&1; then
  SUDO="sudo"
fi

OS="unknown"
PKG="unknown"
if [[ "$OSTYPE" == "linux-gnu"* ]]; then
  if command -v apt-get >/dev/null 2>&1; then PKG="apt"; OS="linux"; fi
  if command -v dnf      >/dev/null 2>&1; then PKG="dnf"; OS="linux"; fi
  if command -v yum      >/dev/null 2>&1; then PKG="yum"; OS="linux"; fi
  if command -v pacman   >/dev/null 2>&1; then PKG="pacman"; OS="linux"; fi
elif [[ "$OSTYPE" == "darwin"* ]]; then
  OS="macos"; PKG="brew"
fi

# ---------- Package manager helpers ----------
ensure_pkg() {
  local pkgs=("$@")
  case "$PKG" in
    apt)
      $SUDO apt-get update -y
      $SUDO apt-get install -y "${pkgs[@]}"
      ;;
    dnf)
      $SUDO dnf install -y "${pkgs[@]}"
      ;;
    yum)
      $SUDO yum install -y "${pkgs[@]}"
      ;;
    pacman)
      $SUDO pacman -Sy --noconfirm "${pkgs[@]}"
      ;;
    brew)
      brew install "${pkgs[@]}"
      ;;
    *)
      warn "Unknown package manager; please install: ${pkgs[*]}"
      ;;
  esac
}

# ---------- Ensure core toolchains ----------
ensure_go() {
  if command -v go >/dev/null 2>&1; then ok "Go already installed ($(go version))"; return; fi
  bold "Installing Go"
  case "$PKG" in
    apt)    ensure_pkg golang ;;
    dnf|yum) ensure_pkg golang ;;
    pacman) ensure_pkg go ;;
    brew)   ensure_pkg go ;;
    *) err "Install Go manually: https://go.dev/dl/"; return 1 ;;
  esac
  ok "Go installed"
}

ensure_python() {
  if command -v python3 >/dev/null 2>&1; then ok "Python already installed ($(python3 --version 2>&1))"; else
    bold "Installing Python 3"
    case "$PKG" in
      apt)    ensure_pkg python3 python3-pip ;;
      dnf|yum) ensure_pkg python3 python3-pip ;;
      pacman) ensure_pkg python python-pip ;;
      brew)   ensure_pkg python ;;
      *) err "Install Python 3 manually"; return 1 ;;
    esac
  fi
  if ! command -v pip3 >/dev/null 2>&1; then
    case "$PKG" in
      apt)    ensure_pkg python3-pip ;;
      dnf|yum) ensure_pkg python3-pip ;;
      pacman) ensure_pkg python-pip ;;
      brew)   : ;; # bundled
      *) warn "pip3 not found; install manually" ;;
    esac
  fi
  ok "Python toolchain ready"
}

ensure_ruby() {
  if command -v ruby >/dev/null 2>&1 && command -v gem >/dev/null 2>&1; then
    ok "Ruby/gem already installed ($(ruby -v))"; return
  fi
  bold "Installing Ruby"
  case "$PKG" in
    apt)    ensure_pkg ruby-full build-essential ;;
    dnf|yum) ensure_pkg ruby ruby-devel make gcc ;;
    pacman) ensure_pkg ruby ;;
    brew)   ensure_pkg ruby ;;
    *) warn "Install Ruby manually";;
  esac
}

ensure_node() {
  if command -v node >/dev/null 2>&1 && command -v npm >/dev/null 2>&1; then
    ok "Node/npm already installed ($(node -v))"; return
  fi
  bold "Installing Node.js"
  case "$PKG" in
    apt)    ensure_pkg nodejs npm ;;
    dnf|yum) ensure_pkg nodejs npm ;;
    pacman) ensure_pkg nodejs npm ;;
    brew)   ensure_pkg node ;;
    *) warn "Install Node/npm manually";;
  esac
}

ensure_rust() {
  if command -v cargo >/dev/null 2>&1; then ok "Rust/cargo already installed"; return; fi
  bold "Installing Rust (rustup)"
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y
  # shellcheck disable=SC1090
  source "$HOME/.cargo/env"
  ok "Rust installed"
}

# ---------- Helpers ----------
detect_pd_asset() {
  # echo "<os>_<arch>" style (linux_amd64, linux_arm64, darwin_amd64, darwin_arm64)
  local uname_s uname_m os arch
  uname_s="$(uname -s)"
  uname_m="$(uname -m)"
  case "$uname_s" in
    Linux)  os="linux" ;;
    Darwin) os="darwin" ;;
    *) os="linux" ;;
  esac
  case "$uname_m" in
    x86_64|amd64) arch="amd64" ;;
    aarch64|arm64) arch="arm64" ;;
    *) arch="amd64" ;;
  esac
  echo "${os}_${arch}"
}

copy_from_gobin() {
  local bin="$1"
  local gobin="${GOBIN:-$HOME/go/bin}"
  if [[ -x "$gobin/$bin" ]]; then
    if [[ -w /usr/local/bin ]]; then
      $SUDO cp "$gobin/$bin" /usr/local/bin/
    fi
    return 0
  fi
  return 1
}

# ---------- Generic installers ----------
install_go_tool() {
  local bin="$1" repo="$2"
  if command -v "$bin" >/dev/null 2>&1; then ok "$bin already present"; return; fi
  ensure_go
  export GO111MODULE=on
  local gobin="${GOBIN:-$HOME/go/bin}"
  mkdir -p "$gobin"
  info "go install $repo"
  if go install "$repo"; then
    copy_from_gobin "$bin" || true
    ok "$bin installed"
  else
    warn "go install failed for $bin ($repo)"
  fi
}

install_pip_pkg() {
  local bin="$1" pkg="$2"
  if command -v "$bin" >/dev/null 2>&1; then ok "$bin already present"; return; fi
  ensure_python
  info "pip3 install -U $pkg"
  python3 -m pip install --user -U "$pkg" || warn "pip install failed for $pkg"
  if command -v "$bin" >/dev/null 2>&1; then ok "$bin installed (pip)"; fi
}

install_gem_pkg() {
  local bin="$1" gemname="$2"
  if command -v "$bin" >/dev/null 2>&1; then ok "$bin already present"; return; fi
  ensure_ruby
  info "gem install $gemname"
  $SUDO gem install "$gemname" || warn "gem install failed for $gemname"
  if command -v "$bin" >/dev/null 2>&1; then ok "$bin installed (gem)"; fi
}

install_npm_pkg() {
  local bin="$1" pkg="$2"
  if command -v "$bin" >/dev/null 2>&1; then ok "$bin already present"; return; fi
  ensure_node
  info "npm i -g $pkg"
  $SUDO npm i -g "$pkg" || warn "npm install failed for $pkg"
  if command -v "$bin" >/dev/null 2>&1; then ok "$bin installed (npm)"; fi
}

install_findomain() {
  if command -v findomain >/dev/null 2>&1; then ok "findomain already present"; return; fi
  bold "Installing findomain (GitHub release)"
  tmp="$(mktemp -d)"
  pushd "$tmp" >/dev/null
  case "$OS" in
    macos)
      curl -LOs https://github.com/findomain/findomain/releases/latest/download/findomain-macos.zip
      unzip -o findomain-macos.zip
      $SUDO mv findomain /usr/local/bin/
      ;;
    linux)
      curl -LOs https://github.com/findomain/findomain/releases/latest/download/findomain-linux.zip
      unzip -o findomain-linux.zip
      $SUDO mv findomain /usr/local/bin/
      ;;
    *)
      warn "Install findomain manually: https://github.com/findomain/findomain/releases"
      ;;
  esac
  popd >/dev/null
  ok "findomain installed"
}

install_feroxbuster() {
  if command -v feroxbuster >/dev/null 2>&1; then ok "feroxbuster already present"; return; fi
  bold "Installing feroxbuster"
  # Prefer cargo path; build if necessary
  if ! command -v cargo >/dev/null 2>&1; then
    warn "cargo not found; installing Rust"
    ensure_rust
  fi
  info "cargo install --locked feroxbuster"
  cargo install --locked feroxbuster || { warn "cargo install feroxbuster failed"; return; }
  ok "feroxbuster installed (cargo)"
}

install_massdns() {
  if command -v massdns >/dev/null 2>&1; then ok "massdns already present"; return; fi
  bold "Installing massdns (build)"
  ensure_pkg git make gcc
  tmp="$(mktemp -d)"
  pushd "$tmp" >/dev/null
  git clone --depth=1 https://github.com/blechschmidt/massdns.git
  cd massdns
  make
  $SUDO cp bin/massdns /usr/local/bin/
  popd >/dev/null
  ok "massdns installed"
}

install_nmap_and_dig() {
  if ! command -v nmap >/dev/null 2>&1; then
    bold "Installing nmap"
    case "$PKG" in
      apt)    ensure_pkg nmap ;;
      dnf|yum) ensure_pkg nmap ;;
      pacman) ensure_pkg nmap ;;
      brew)   ensure_pkg nmap ;;
    esac
  else ok "nmap already present"; fi

  if ! command -v dig >/dev/null 2>&1; then
    bold "Installing dig"
    case "$PKG" in
      apt)    ensure_pkg dnsutils ;;
      dnf|yum) ensure_pkg bind-utils ;;
      pacman) ensure_pkg bind ;;
      brew)   ensure_pkg bind ;;
    esac
  else ok "dig already present"; fi
}

# ----- Special handling: certinfo with release fallback -----
install_certinfo() {
  if command -v certinfo >/dev/null 2>&1; then ok "certinfo already present"; return; fi
  bold "Installing certinfo"
  install_go_tool certinfo "github.com/projectdiscovery/certinfo/cmd/certinfo@latest"
  if command -v certinfo >/dev/null 2>&1; then return; fi
  warn "Falling back to ProjectDiscovery release binary for certinfo"
  local tag="latest" flavor
  flavor="$(detect_pd_asset)"
  tmp="$(mktemp -d)"
  pushd "$tmp" >/dev/null
  url="https://github.com/projectdiscovery/certinfo/releases/${tag}/download/certinfo_${flavor}.zip"
  if curl -fsSL -o certinfo.zip "$url"; then
    unzip -o certinfo.zip
    if [[ -f certinfo ]]; then
      $SUDO mv certinfo /usr/local/bin/
      ok "certinfo installed (release)"
    else
      warn "certinfo release archive did not contain binary"
    fi
  else
    warn "Could not download certinfo release"
  fi
  popd >/dev/null
}

# ----- Special handling: Subdominator prefers pipx -----
install_subdominator() {
  if command -v subdominator >/dev/null 2>&1; then ok "subdominator already present"; return; fi
  ensure_python
  if command -v pipx >/dev/null 2>&1; then
    info "pipx install subdominator"
    if pipx install subdominator || pipx install git+https://github.com/RevoltSecurities/Subdominator; then
      ok "subdominator installed (pipx)"
      return
    fi
  fi
  info "pip3 install -U subdominator (with GitHub fallback)"
  python3 -m pip install --user -U subdominator || python3 -m pip install --user -U git+https://github.com/RevoltSecurities/Subdominator
  if command -v subdominator >/dev/null 2>&1; then ok "subdominator installed (pip)"; else warn "subdominator install failed"; fi
}

# ---------- Install list ----------
# (A) Ensure build deps for naabu (pcap), etc.
bold "Ensuring build dependencies (compiler, pkg-config, libpcap headers)"
case "$PKG" in
  apt)    ensure_pkg build-essential pkg-config libpcap-dev libpcap0.8-dev libsystemd-dev libdbus-1-dev libcap-dev libcap2-bin ;;
  dnf)    ensure_pkg @development-tools pkgconfig libpcap-devel systemd-devel dbus-devel libcap-devel ;;
  yum)    ensure_pkg @'Development Tools' pkgconfig libpcap-devel systemd-devel dbus-devel libcap-devel ;;
  pacman) ensure_pkg base-devel pkgconf libpcap ;;
  brew)   ensure_pkg pkg-config libpcap ;;
esac

# (1) GO tools (bin => repo@version)
declare -A GO_TOOLS=(
  # core
  [subfinder]="github.com/projectdiscovery/subfinder/v2/cmd/subfinder@latest"
  [amass]="github.com/owasp-amass/amass/v4/...@latest"
  [dnsx]="github.com/projectdiscovery/dnsx/cmd/dnsx@latest"
  [httprobe]="github.com/tomnomnom/httprobe@latest"
  [httpx]="github.com/projectdiscovery/httpx/cmd/httpx@latest"
  [subzy]="github.com/LukaSikic/subzy@latest"
  [gowitness]="github.com/sensepost/gowitness@latest"
  [gau]="github.com/lc/gau/v2/cmd/gau@latest"
  [hakrawler]="github.com/hakluke/hakrawler@latest"
  [gf]="github.com/tomnomnom/gf@latest"
  [hakcheckurl]="github.com/hakluke/hakcheckurl@latest"
  [gitleaks]="github.com/gitleaks/gitleaks/v8@latest"
  [ffuf]="github.com/ffuf/ffuf@latest"
  [assetfinder]="github.com/tomnomnom/assetfinder@latest"
  [puredns]="github.com/d3mondev/puredns/v2@latest"
  [shuffledns]="github.com/projectdiscovery/shuffledns/cmd/shuffledns@latest"
  [naabu]="github.com/projectdiscovery/naabu/v2/cmd/naabu@latest"
  [katana]="github.com/projectdiscovery/katana/cmd/katana@latest"
  [gospider]="github.com/jaeles-project/gospider@latest"
  [xurlfind3r]="github.com/hueristiq/xurlfind3r/cmd/xurlfind3r@latest"
  [xcrawl3r]="github.com/hueristiq/xcrawl3r/cmd/xcrawl3r@latest"
  [GoLinkFinder]="github.com/0xsha/GoLinkFinder@latest"
  [cariddi]="github.com/edoardottt/cariddi/cmd/cariddi@latest"
  # fixes/new
  [dnstake]="github.com/pwnesia/dnstake/cmd/dnstake@latest"
  [subdog]="github.com/rix4uni/subdog@latest"
  [jsfinder]="github.com/kacakb/jsfinder@latest"
  [goop]="github.com/deletescape/goop@latest"
  [mantra]="github.com/Brosck/mantra@latest"
  [galer]="github.com/dwisiswant0/galer@latest"
  [gourlex]="github.com/trap-bytes/gourlex@latest"
  [urlfinder]="github.com/projectdiscovery/urlfinder/cmd/urlfinder@latest"
  [subjs]="github.com/lc/subjs@latest"
  [shortscan]="github.com/bitquark/shortscan/cmd/shortscan@latest"
  [otxurls]="github.com/lc/otxurls@latest"
  [cero]="github.com/glebarez/cero@latest"
)

# (2) Python/pip packages (bin => pip-name)
declare -A PIP_TOOLS=(
  [paramspider]="paramspider"
  [arjun]="arjun"
  [waymore]="waymore"
  [dirsearch]="dirsearch"
  [wfuzz]="wfuzz"
  [s3scanner]="s3scanner"
)

# (3) Ruby gems (bin => gem)
declare -A GEM_TOOLS=(
  [whatweb]="whatweb"
  [wpscan]="wpscan"
)

# (4) npm global (bin => package)
declare -A NPM_TOOLS=(
  [wappalyzer]="@wappalyzer/cli"
)

# ---------- Run ----------
bold "ReconEngine toolchain installer"
info "Detected: OS=$OS PKG=$PKG"
ensure_pkg git curl unzip jq >/dev/null 2>&1 || true

# System packages (nmap/dig)
install_nmap_and_dig

# Findomain, feroxbuster, massdns (special)
install_findomain
install_feroxbuster
install_massdns

# Go tools
for bin in "${!GO_TOOLS[@]}"; do
  install_go_tool "$bin" "${GO_TOOLS[$bin]}"
done

# certinfo (special: go then release fallback)
install_certinfo

# pip tools
for bin in "${!PIP_TOOLS[@]}"; do
  install_pip_pkg "$bin" "${PIP_TOOLS[$bin]}"
done

# Subdominator (pipx preferred)
install_subdominator

# Ruby gems
for bin in "${!GEM_TOOLS[@]}"; do
  install_gem_pkg "$bin" "${GEM_TOOLS[$bin]}"
done

# npm tools
for bin in "${!NPM_TOOLS[@]}"; do
  install_npm_pkg "$bin" "${NPM_TOOLS[$bin]}"
done

echo
bold "Manual/confirmable installs"
MISSING_MSGS=(
  "disclo → install from the repo used in your engine (unknown canonical)"
  "uforall / urlfinder (alt forks) / github-endpoints / pathfinder / pathcrawler / roboxtractor / robotxt / crawley → confirm exact repos/forks if you want these automated (some names overlap across projects)"
)
for m in "${MISSING_MSGS[@]}"; do warn "$m"; done

echo
bold "All done."
echo "If a command still isn't found, open a new shell or add to PATH:"
echo "  - \$HOME/go/bin"
echo "  - \$HOME/.local/bin"
echo "  - /usr/local/bin"
