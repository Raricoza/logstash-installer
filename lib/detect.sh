#!/usr/bin/env bash
# detect.sh — distro, package manager, architecture detection

detect_distro() {
    LS_PKG_MGR=""
    LS_DISTRO=""
    LS_ARCH=""

    local id="" id_like=""

    if [[ -f /etc/os-release ]]; then
        # shellcheck disable=SC1091
        id=$(. /etc/os-release && echo "${ID:-}")
        id_like=$(. /etc/os-release && echo "${ID_LIKE:-}")
    fi

    local combined="${id} ${id_like}"

    case "${combined}" in
        *debian*|*ubuntu*)
            LS_PKG_MGR="deb"
            LS_DISTRO="${id}"
            ;;
        *rhel*|*centos*|*fedora*|*rocky*|*alma*)
            LS_PKG_MGR="rpm"
            LS_DISTRO="${id}"
            ;;
        *)
            LS_PKG_MGR="tar"
            LS_DISTRO="${id:-unknown}"
            ;;
    esac

    local machine
    machine=$(uname -m)
    case "${machine}" in
        x86_64)  LS_ARCH="x86_64" ;;
        aarch64) LS_ARCH="aarch64" ;;
        arm64)   LS_ARCH="aarch64" ;;
        *)
            die "Unsupported architecture: ${machine}"
            ;;
    esac

    export LS_PKG_MGR LS_DISTRO LS_ARCH
}

check_root_for_system_install() {
    if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
        die "Install & Configure mode requires root. Re-run with: sudo $0 $*"
    fi
}

check_deps() {
    local missing=()
    for cmd in curl sed grep base64; do
        command -v "${cmd}" &>/dev/null || missing+=("${cmd}")
    done
    if [[ ${#missing[@]} -gt 0 ]]; then
        die "Missing required commands: ${missing[*]}"
    fi
}
