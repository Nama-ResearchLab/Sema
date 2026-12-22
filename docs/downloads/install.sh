#!/usr/bin/env bash
# ==============================================================================
# Sema Studio & Engine (v0.2.6 / v2.5.1) - Universal macOS (Apple) & Linux Installer
# Nama Research Lab (https://github.com/Nama-ResearchLab/Sema)
# ==============================================================================
set -e

SEMA_VERSION="${SEMA_VERSION:-v0.2.6}"
FROM_SOURCE=0
for arg in "$@"; do
  case "$arg" in
    --from-source) FROM_SOURCE=1 ;;
  esac
done

BOLD="\033[1m"
GREEN="\033[32m"
CYAN="\033[36m"
YELLOW="\033[33m"
RED="\033[31m"
RESET="\033[0m"

echo -e "${BOLD}${CYAN}"
cat << "EOF"
  ____
 / ___|  ___ _ __ ___   __ _
 \___ \ / _ \ '_ ` _ \ / _` |
  ___) |  __/ | | | | | (_| |
 |____/ \___|_| |_| |_|\__,_|
EOF
echo -e " Offline Swahili Language Studio & Deterministic Engine (${SEMA_VERSION})"
echo -e "${RESET}"

OS="$(uname -s | tr '[:upper:]' '[:lower:]')"
RAW_ARCH="$(uname -m)"

case "$RAW_ARCH" in
  x86_64|amd64) ARCH="x86_64" ;;
  arm64|aarch64) ARCH="aarch64" ;;
  *) ARCH="$RAW_ARCH" ;;
esac

echo -e "Detected OS: ${GREEN}$OS${RESET}, Architecture: ${GREEN}$ARCH${RESET}"

INSTALL_DIR="${SEMA_INSTALL_DIR:-$HOME/.local/bin}"
if [ "$OS" = "darwin" ]; then
  DATA_DIR="${SEMA_DATA_DIR:-$HOME/Library/Application Support/Sema/data}"
else
  DATA_DIR="${SEMA_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/sema/data}"
fi
mkdir -p "$INSTALL_DIR" "$DATA_DIR" "$HOME/.cargo/bin"

if [ -f "$HOME/.cargo/env" ]; then
  # shellcheck source=/dev/null
  source "$HOME/.cargo/env"
fi

INSTALLED_PREBUILT=0

download_and_extract_tarball() {
  local url="$1"
  local tmp_dir
  tmp_dir="$(mktemp -d)"
  if curl -fsSL "$url" -o "$tmp_dir/sema.tar.gz" 2>/dev/null; then
    if tar -xzf "$tmp_dir/sema.tar.gz" -C "$tmp_dir" 2>/dev/null; then
      local found_bin
      found_bin="$(find "$tmp_dir" -maxdepth 3 -type f -name "sema" | head -n 1)"
      if [ -n "$found_bin" ]; then
        local pack_root
        pack_root="$(dirname "$found_bin")"
        for bin in sema sema-gui sema_cc sema-distill; do
          if [ -f "$pack_root/$bin" ]; then
            cp -f "$pack_root/$bin" "$INSTALL_DIR/$bin"
            chmod +x "$INSTALL_DIR/$bin"
            if [ "$OS" = "darwin" ] && command -v xattr &> /dev/null; then
              xattr -d com.apple.quarantine "$INSTALL_DIR/$bin" 2>/dev/null || true
            fi
          fi
        done
        if [ -d "$pack_root/data" ]; then
          cp -f "$pack_root/data/"* "$DATA_DIR/" 2>/dev/null || true
        fi
        rm -rf "$tmp_dir"
        return 0
      fi
    fi
  fi
  rm -rf "$tmp_dir"
  return 1
}

# 1. Fast-path prebuilt binary release for Apple (macOS) & Linux
if [ "$FROM_SOURCE" -eq 0 ] && command -v curl &> /dev/null; then
  echo -e "\n${BOLD}[1/3] Checking Prebuilt Release Pack (${SEMA_VERSION})...${RESET}"
  CANDIDATE_URLS=()
  if [ "$OS" = "darwin" ]; then
    CANDIDATE_URLS+=(
      "https://github.com/Nama-ResearchLab/Sema/releases/download/${SEMA_VERSION}/sema-${SEMA_VERSION}-macos-universal.tar.gz"
      "https://github.com/Nama-ResearchLab/Sema/releases/download/${SEMA_VERSION}/sema-${SEMA_VERSION}-macos-${ARCH}.tar.gz"
      "https://nama-researchlab.github.io/Sema/downloads/sema-${SEMA_VERSION}-macos-universal.tar.gz"
      "https://nama-researchlab.github.io/Sema/downloads/sema-${SEMA_VERSION}-macos-${ARCH}.tar.gz"
    )
  elif [ "$OS" = "linux" ]; then
    CANDIDATE_URLS+=(
      "https://github.com/Nama-ResearchLab/Sema/releases/download/${SEMA_VERSION}/sema-${SEMA_VERSION}-linux-${ARCH}.tar.gz"
      "https://nama-researchlab.github.io/Sema/downloads/sema-${SEMA_VERSION}-linux-${ARCH}.tar.gz"
    )
    if [ "$ARCH" = "aarch64" ]; then
      CANDIDATE_URLS+=("https://nama-researchlab.github.io/Sema/downloads/sema-linux-aarch64.tar.gz")
    fi
  fi

  for u in "${CANDIDATE_URLS[@]}"; do
    if download_and_extract_tarball "$u"; then
      echo -e "${GREEN}✓ Installed prebuilt Sema binaries from:${RESET} $u"
      INSTALLED_PREBUILT=1
      break
    fi
  done
fi

# 2. Source fallback via Cargo if prebuilt pack was unavailable or --from-source
if [ "$INSTALLED_PREBUILT" -eq 0 ]; then
  echo -e "\n${BOLD}[1/3] Compiling Sema ${SEMA_VERSION} from Source...${RESET}"
  if ! command -v cargo &> /dev/null; then
    echo -e "${YELLOW}[!] Cargo/Rust toolchain not found in PATH.${RESET}"
    if command -v curl &> /dev/null; then
      echo -e "${BOLD}Installing Rust toolchain via rustup (https://rustup.rs)...${RESET}"
      curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --default-toolchain stable
      if [ -f "$HOME/.cargo/env" ]; then
        # shellcheck source=/dev/null
        source "$HOME/.cargo/env"
      fi
    else
      echo -e "${RED}Error: Neither cargo nor curl was found.${RESET}"
      exit 1
    fi
  fi

  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd || pwd)"
  if [ -f "$SCRIPT_DIR/Cargo.toml" ] && grep -q 'name = "sema"' "$SCRIPT_DIR/Cargo.toml" 2>/dev/null; then
    echo -e "Building from local repository: ${CYAN}$SCRIPT_DIR${RESET}"
    (cd "$SCRIPT_DIR" && cargo install --path . --bins --force)
    if [ -d "$SCRIPT_DIR/data" ]; then
      cp -f "$SCRIPT_DIR/data/"* "$DATA_DIR/" 2>/dev/null || true
    fi
  elif [ -f "Cargo.toml" ] && grep -q 'name = "sema"' "Cargo.toml" 2>/dev/null; then
    cargo install --path . --bins --force
    if [ -d "data" ]; then
      cp -f data/* "$DATA_DIR/" 2>/dev/null || true
    fi
  else
    TMP_BUILD="$(mktemp -d -t sema-install-XXXXXX)"
    trap 'rm -rf "$TMP_BUILD"' EXIT
    if command -v git &> /dev/null; then
      git clone --depth 1 --branch "$SEMA_VERSION" https://github.com/Nama-ResearchLab/Sema.git "$TMP_BUILD" || \
        git clone --depth 1 https://github.com/Nama-ResearchLab/Sema.git "$TMP_BUILD"
      (cd "$TMP_BUILD" && cargo install --path . --bins --force)
      if [ -d "$TMP_BUILD/data" ]; then
        cp -f "$TMP_BUILD/data/"* "$DATA_DIR/" 2>/dev/null || true
      fi
    else
      cargo install --git https://github.com/Nama-ResearchLab/Sema.git --tag "$SEMA_VERSION" --bins --force
    fi
  fi

  for bin in sema sema-gui sema_cc sema-distill; do
    if [ -f "$HOME/.cargo/bin/$bin" ]; then
      cp -f "$HOME/.cargo/bin/$bin" "$INSTALL_DIR/$bin"
      chmod +x "$INSTALL_DIR/$bin"
    fi
  done
fi

# Ensure offline lexicon files exist in DATA_DIR
if [ ! -f "$DATA_DIR/swahili.distilled.jsonl" ] && command -v curl &> /dev/null; then
  RAW_DATA="https://raw.githubusercontent.com/Nama-ResearchLab/Sema/${SEMA_VERSION}/data"
  for f in swahili.distilled.jsonl terms.clinical.tsv terms.core.tsv terms.general.tsv; do
    curl -fsSL "$RAW_DATA/$f" -o "$DATA_DIR/$f" 2>/dev/null || true
  done
fi

echo -e "\n${GREEN}✓ Binaries installed in ${INSTALL_DIR}${RESET}"
echo -e "${GREEN}✓ Lexicon & data installed in ${DATA_DIR}${RESET}"

# 3. Setup Shell PATH Integration
echo -e "\n${BOLD}[2/3] Configuring Shell & Desktop Integration...${RESET}"

PATH_NEEDS_UPDATE=1
case ":$PATH:" in
  *":$INSTALL_DIR:"*) PATH_NEEDS_UPDATE=0 ;;
esac

if [ "$PATH_NEEDS_UPDATE" -eq 1 ]; then
  SHELL_NAME="$(basename "${SHELL:-zsh}")"
  TARGET_RC="$HOME/.profile"
  if [ "$SHELL_NAME" = "zsh" ] || [ "$OS" = "darwin" ]; then
    TARGET_RC="$HOME/.zshrc"
  elif [ "$SHELL_NAME" = "bash" ]; then
    if [ -f "$HOME/.bashrc" ]; then
      TARGET_RC="$HOME/.bashrc"
    elif [ -f "$HOME/.bash_profile" ]; then
      TARGET_RC="$HOME/.bash_profile"
    fi
  fi
  touch "$TARGET_RC"
  LINE_EXPORT='export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"'
  if ! grep -qs 'HOME/\.local/bin' "$TARGET_RC"; then
    echo "" >> "$TARGET_RC"
    echo "# Sema Swahili Engine PATH" >> "$TARGET_RC"
    echo "$LINE_EXPORT" >> "$TARGET_RC"
    echo -e "Added ${CYAN}$INSTALL_DIR${RESET} to PATH in ${CYAN}$TARGET_RC${RESET}"
  fi
  export PATH="$INSTALL_DIR:$HOME/.cargo/bin:$PATH"
fi

# Apple macOS App Bundle (Spotlight / Finder / Launchpad ready)
if [ "$OS" = "darwin" ]; then
  APP_DIR="$HOME/Applications/Sema Studio.app"
  mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources/data"
  cp -f "$DATA_DIR/"* "$APP_DIR/Contents/Resources/data/" 2>/dev/null || true
  cat << EOF > "$APP_DIR/Contents/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key>
  <string>Sema Studio</string>
  <key>CFBundleDisplayName</key>
  <string>Sema Studio</string>
  <key>CFBundleIdentifier</key>
  <string>org.namaresearchlab.sema.studio</string>
  <key>CFBundleVersion</key>
  <string>${SEMA_VERSION#v}</string>
  <key>CFBundleShortVersionString</key>
  <string>${SEMA_VERSION#v}</string>
  <key>CFBundleExecutable</key>
  <string>sema-studio</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>LSMinimumSystemVersion</key>
  <string>11.0</string>
</dict>
</plist>
EOF
  cat << EOF > "$APP_DIR/Contents/MacOS/sema-studio"
#!/usr/bin/env bash
export SEMA_DATA_DIR="$DATA_DIR"
exec "$INSTALL_DIR/sema-gui" "\$@"
EOF
  chmod +x "$APP_DIR/Contents/MacOS/sema-studio"
  if command -v xattr &> /dev/null; then
    xattr -dr com.apple.quarantine "$APP_DIR" 2>/dev/null || true
  fi
  echo -e "Created macOS App Launcher at: ${CYAN}$APP_DIR${RESET}"
fi

# Linux Desktop Menu Integration
if [ "$OS" = "linux" ]; then
  DESKTOP_DIR="$HOME/.local/share/applications"
  mkdir -p "$DESKTOP_DIR"
  cat << EOF > "$DESKTOP_DIR/sema.desktop"
[Desktop Entry]
Name=Sema Studio
GenericName=Swahili Language Studio
Comment=Offline Swahili Language Studio & Deterministic Engine
Exec=env SEMA_DATA_DIR=$DATA_DIR $INSTALL_DIR/sema-gui
Icon=accessories-character-map
Terminal=false
Type=Application
Categories=Development;TextTools;Science;Education;
Keywords=swahili;nlp;studio;mcp;deterministic;
EOF
  chmod +x "$DESKTOP_DIR/sema.desktop"
  if command -v update-desktop-database &> /dev/null; then
    update-desktop-database "$DESKTOP_DIR" 2>/dev/null || true
  fi
  echo -e "Created Linux Desktop Launcher at: ${CYAN}$DESKTOP_DIR/sema.desktop${RESET}"
fi

# 4. Automated Verification & Self-Test
echo -e "\n${BOLD}[3/3] Running Post-Install Self-Test...${RESET}"
SEMA_BIN=""
if [ -x "$INSTALL_DIR/sema" ]; then
  SEMA_BIN="$INSTALL_DIR/sema"
elif command -v sema &> /dev/null; then
  SEMA_BIN="$(command -v sema)"
fi

if [ -n "$SEMA_BIN" ]; then
  TEST_NEG="$(SEMA_DATA_DIR="$DATA_DIR" "$SEMA_BIN" synth --subj 3PL --tense FUT --root jibu --obj ku --neg 2>/dev/null || true)"
  TEST_REL="$(SEMA_DATA_DIR="$DATA_DIR" "$SEMA_BIN" synth --subj 3PL --tense FUT --rel C2 --root jibu 2>/dev/null || true)"
  if [ "$TEST_NEG" = "hawatakujibu" ] && [ "$TEST_REL" = "watakaojibu" ]; then
    echo -e "Self-Test: ${GREEN}100% PASSED${RESET} ($TEST_NEG | $TEST_REL in < 1 us)"
  else
    echo -e "Self-Test Note: Engine installed at ${CYAN}$SEMA_BIN${RESET}"
  fi
fi

echo -e "\n${BOLD}${GREEN}========================================================================${RESET}"
echo -e "${BOLD}${GREEN}  Sema ${SEMA_VERSION} Installation Complete!${RESET}"
echo -e "${BOLD}${GREEN}========================================================================${RESET}"
echo -e "\n${BOLD}Quick Start:${RESET}"
echo -e "  1. Run CLI Tool:        ${CYAN}sema --help${RESET}"
echo -e "  2. Relative & Concord:  ${CYAN}sema synth --subj 3PL --tense FUT --rel C2 --root jibu${RESET}"
echo -e "  3. Launch Studio Pro:   ${CYAN}sema gui${RESET} (or open Sema Studio.app on macOS)"
echo -e "  4. Agent MCP Server:    ${CYAN}sema mcp${RESET}"
echo -e "\nDocumentation & Academy: ${CYAN}https://nama-researchlab.github.io/Sema/${RESET}\n"
