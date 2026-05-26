#!/usr/bin/env bash
# Logstash Installer — install, configure, and validate Logstash for Elastic outputs
# Usage:
#   sudo ./install.sh             # interactive mode picker
#   sudo ./install.sh --install   # install + configure + validate
#        ./install.sh --configure # configure + validate (existing install)
#        ./install.sh --help

set -euo pipefail

INSTALLER_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# ── Colour helpers ─────────────────────────────────────────────────────────────

_has_color() { [[ -t 1 ]] && command -v tput &>/dev/null && tput colors &>/dev/null 2>&1; }

if _has_color; then
    _C_RESET="\033[0m"
    _C_GREEN="\033[0;32m"
    _C_YELLOW="\033[1;33m"
    _C_RED="\033[0;31m"
    _C_BOLD="\033[1m"
    _C_CYAN="\033[0;36m"
else
    _C_RESET="" _C_GREEN="" _C_YELLOW="" _C_RED="" _C_BOLD="" _C_CYAN=""
fi

info()  { echo -e "${_C_CYAN}[INFO]${_C_RESET}  $*"; }
ok()    { echo -e "${_C_GREEN}[OK]${_C_RESET}    $*"; }
warn()  { echo -e "${_C_YELLOW}[WARN]${_C_RESET}  $*" >&2; }
die()   { echo -e "${_C_RED}[ERROR]${_C_RESET} $*" >&2; exit 1; }

export -f info ok warn die

# ── Source library modules ─────────────────────────────────────────────────────

# shellcheck source=lib/detect.sh
source "${INSTALLER_DIR}/lib/detect.sh"
# shellcheck source=lib/install.sh
source "${INSTALLER_DIR}/lib/install.sh"
# shellcheck source=lib/configure.sh
source "${INSTALLER_DIR}/lib/configure.sh"
# shellcheck source=lib/test.sh
source "${INSTALLER_DIR}/lib/test.sh"

# ── Helpers ────────────────────────────────────────────────────────────────────

_print_help() {
    echo ""
    echo -e "${_C_BOLD}Logstash Installer${_C_RESET}"
    echo ""
    echo "Usage:"
    echo "  sudo ./install.sh             Interactive mode — prompts you to choose"
    echo "  sudo ./install.sh --install   Download, install, configure, and validate"
    echo "       ./install.sh --configure Configure an existing install and validate"
    echo "       ./install.sh --help      Show this message"
    echo ""
    echo "Supported outputs: Elasticsearch, Elastic Cloud (cloud_id), Elastic Serverless"
    echo "Supported distros: Debian/Ubuntu (apt), RHEL/Rocky/Alma/Fedora (rpm), other (tar.gz)"
    echo ""
}

# ── Argument parsing ───────────────────────────────────────────────────────────

MODE=""

while [[ $# -gt 0 ]]; do
    case "${1}" in
        --install)    MODE="install"    ;;
        --configure)  MODE="configure"  ;;
        --help|-h)    _print_help; exit 0 ;;
        *) die "Unknown argument: ${1}. Use --install, --configure, or --help." ;;
    esac
    shift
done

# ── Interactive mode picker ────────────────────────────────────────────────────

_pick_mode() {
    echo ""
    echo -e "${_C_BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${_C_RESET}"
    echo -e "${_C_BOLD}  Logstash Installer${_C_RESET}"
    echo -e "${_C_BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${_C_RESET}"
    echo ""
    echo "  1) Install & Configure  — download Logstash, install, configure output, validate"
    echo "  2) Configure only       — configure an existing Logstash install and validate"
    echo "  q) Quit"
    echo ""
    read -r -p "Select mode [1/2/q]: " mode_choice
    case "${mode_choice}" in
        1) MODE="install" ;;
        2) MODE="configure" ;;
        q|Q|quit|exit) echo "Bye."; exit 0 ;;
        *) die "Invalid choice: ${mode_choice}" ;;
    esac
}

# ── Main ───────────────────────────────────────────────────────────────────────

main() {
    check_deps

    [[ -z "${MODE}" ]] && _pick_mode

    case "${MODE}" in
        install)
            check_root_for_system_install "$@"
            detect_distro
            echo ""
            info "Detected: distro=${LS_DISTRO}, package_manager=${LS_PKG_MGR}, arch=${LS_ARCH}"

            do_install
            do_configure
            test_connection
            run_test "${PIPELINE_FILE}" "${LS_SETTINGS_DIR}"
            ;;

        configure)
            # configure does not need root in all cases (tar install in $HOME)
            if ! load_state; then
                detect_existing_install
            fi

            if [[ -z "${LS_BIN:-}" ]] || [[ ! -x "${LS_BIN}" ]]; then
                detect_existing_install
            fi

            do_configure
            test_connection
            run_test "${PIPELINE_FILE}" "${LS_SETTINGS_DIR}"
            ;;
    esac
}

main "$@"
