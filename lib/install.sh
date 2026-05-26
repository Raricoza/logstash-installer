#!/usr/bin/env bash
# install.sh — download and install Logstash via deb, rpm, or tar.gz

prompt_version() {
    local default="8.x"
    echo ""
    echo "Available Logstash major versions:"
    echo "  1) 8.x  (long-term support)"
    echo "  2) 9.x  (latest)"
    echo ""
    read -r -p "Select version [1-2, default=1 (8.x)]: " v_choice
    case "${v_choice}" in
        2) LS_MAJOR="9.x" ;;
        *) LS_MAJOR="8.x" ;;
    esac
    export LS_MAJOR
    info "Using Logstash ${LS_MAJOR}"
}

do_install() {
    prompt_version

    case "${LS_PKG_MGR}" in
        deb) _install_deb ;;
        rpm) _install_rpm ;;
        tar) _install_tar ;;
    esac
}

_install_deb() {
    info "Installing Logstash via apt (Elastic repo for ${LS_MAJOR})..."

    local keyring="/usr/share/keyrings/elastic-keyring.gpg"
    local sources_file="/etc/apt/sources.list.d/elastic-${LS_MAJOR%.x}.list"

    if [[ ! -f "${keyring}" ]]; then
        info "Importing Elastic GPG key..."
        curl -fsSL https://artifacts.elastic.co/GPG-KEY-elasticsearch \
            | gpg --dearmor -o "${keyring}" \
            || die "Failed to import Elastic GPG key"
    fi

    echo "deb [signed-by=${keyring}] https://artifacts.elastic.co/packages/${LS_MAJOR}/apt stable main" \
        > "${sources_file}"

    apt-get update -q || die "apt-get update failed"
    apt-get install -y logstash || die "apt-get install logstash failed"

    LS_HOME="/usr/share/logstash"
    LS_BIN="${LS_HOME}/bin/logstash"
    LS_SETTINGS_DIR="/etc/logstash"
    LS_CONF_DIR="${LS_SETTINGS_DIR}/conf.d"
    LS_INSTALL_TYPE="package"
    _save_state
    ok "Logstash installed via apt."
}

_install_rpm() {
    info "Installing Logstash via rpm (Elastic repo for ${LS_MAJOR})..."

    rpm --import https://artifacts.elastic.co/GPG-KEY-elasticsearch \
        || die "Failed to import Elastic GPG key"

    cat > /etc/yum.repos.d/elastic.repo <<EOF
[elastic-${LS_MAJOR%.x}]
name=Elastic repository for ${LS_MAJOR} packages
baseurl=https://artifacts.elastic.co/packages/${LS_MAJOR}/yum
gpgcheck=1
gpgkey=https://artifacts.elastic.co/GPG-KEY-elasticsearch
enabled=1
autorefresh=1
type=rpm-md
EOF

    if command -v dnf &>/dev/null; then
        dnf install -y logstash || die "dnf install logstash failed"
    else
        yum install -y logstash || die "yum install logstash failed"
    fi

    LS_HOME="/usr/share/logstash"
    LS_BIN="${LS_HOME}/bin/logstash"
    LS_SETTINGS_DIR="/etc/logstash"
    LS_CONF_DIR="${LS_SETTINGS_DIR}/conf.d"
    LS_INSTALL_TYPE="package"
    _save_state
    ok "Logstash installed via rpm."
}

_install_tar() {
    info "No supported package manager found. Falling back to tar.gz install."

    local default_version="8.17.5"
    read -r -p "Logstash version to install [default: ${default_version}]: " LS_VERSION
    LS_VERSION="${LS_VERSION:-${default_version}}"

    local base_url="https://artifacts.elastic.co/downloads/logstash"
    local filename="logstash-${LS_VERSION}-linux-${LS_ARCH}.tar.gz"
    local url="${base_url}/${filename}"
    local sha_url="${url}.sha512"

    # install destination
    local install_parent
    if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
        install_parent="/opt"
    else
        install_parent="${HOME}"
    fi

    local install_dir="${install_parent}/logstash-${LS_VERSION}"

    if [[ -d "${install_dir}" ]]; then
        warn "Directory ${install_dir} already exists — skipping download."
    else
        info "Downloading ${filename}..."
        curl -fSL --progress-bar "${url}" -o "/tmp/${filename}" \
            || die "Download failed: ${url}"

        info "Verifying SHA512 checksum..."
        curl -fsSL "${sha_url}" -o "/tmp/${filename}.sha512" \
            || die "Failed to download checksum from ${sha_url}"

        # sha512sum format: <hash>  <filename>
        local expected_hash
        expected_hash=$(awk '{print $1}' "/tmp/${filename}.sha512")
        local actual_hash
        actual_hash=$(sha512sum "/tmp/${filename}" | awk '{print $1}')

        if [[ "${expected_hash}" != "${actual_hash}" ]]; then
            rm -f "/tmp/${filename}" "/tmp/${filename}.sha512"
            die "SHA512 checksum mismatch! The download may be corrupt."
        fi

        info "Extracting to ${install_parent}..."
        tar -xzf "/tmp/${filename}" -C "${install_parent}" \
            || die "Extraction failed"
        rm -f "/tmp/${filename}" "/tmp/${filename}.sha512"
    fi

    # symlink
    if [[ "${EUID:-$(id -u)}" -eq 0 ]] && [[ -d /usr/local/bin ]]; then
        ln -sf "${install_dir}/bin/logstash" /usr/local/bin/logstash
    fi

    LS_HOME="${install_dir}"
    LS_BIN="${install_dir}/bin/logstash"
    LS_SETTINGS_DIR="${install_dir}/config"
    LS_CONF_DIR="${install_dir}/config/conf.d"
    LS_INSTALL_TYPE="tar"
    mkdir -p "${LS_CONF_DIR}"
    _save_state
    ok "Logstash ${LS_VERSION} installed to ${install_dir}."
}

_save_state() {
    cat > "${HOME}/.logstash-installer.env" <<EOF
# Written by logstash-installer on $(date -u +"%Y-%m-%dT%H:%M:%SZ")
export LS_HOME="${LS_HOME}"
export LS_BIN="${LS_BIN}"
export LS_SETTINGS_DIR="${LS_SETTINGS_DIR}"
export LS_CONF_DIR="${LS_CONF_DIR}"
export LS_INSTALL_TYPE="${LS_INSTALL_TYPE}"
EOF
    chmod 600 "${HOME}/.logstash-installer.env"
    export LS_HOME LS_BIN LS_SETTINGS_DIR LS_CONF_DIR LS_INSTALL_TYPE
}

load_state() {
    local state_file="${HOME}/.logstash-installer.env"
    if [[ -f "${state_file}" ]]; then
        # shellcheck disable=SC1090
        source "${state_file}"
        return 0
    fi
    return 1
}

detect_existing_install() {
    # Already loaded via load_state
    if [[ -n "${LS_BIN:-}" ]] && [[ -x "${LS_BIN}" ]]; then
        info "Found Logstash at: ${LS_BIN}"
        return 0
    fi

    # Try common locations
    local candidates=(
        "/usr/share/logstash/bin/logstash"
        "/opt/logstash/bin/logstash"
        "$(command -v logstash 2>/dev/null || true)"
    )
    for candidate in "${candidates[@]}"; do
        if [[ -x "${candidate}" ]]; then
            LS_BIN="${candidate}"
            LS_HOME="$(dirname "$(dirname "${candidate}")")"
            # guess settings dir
            if [[ -d "/etc/logstash" ]]; then
                LS_SETTINGS_DIR="/etc/logstash"
                LS_CONF_DIR="/etc/logstash/conf.d"
                LS_INSTALL_TYPE="package"
            else
                LS_SETTINGS_DIR="${LS_HOME}/config"
                LS_CONF_DIR="${LS_HOME}/config/conf.d"
                LS_INSTALL_TYPE="tar"
            fi
            mkdir -p "${LS_CONF_DIR}"
            _save_state
            info "Found Logstash at: ${LS_BIN}"
            return 0
        fi
    done

    # Manual path
    echo ""
    echo "Could not auto-detect an existing Logstash installation."
    read -r -p "Enter the full path to the logstash binary (or leave blank to abort): " manual_bin
    if [[ -z "${manual_bin}" ]]; then
        die "No Logstash binary found. Run with --install to install first."
    fi
    if [[ ! -x "${manual_bin}" ]]; then
        die "Not executable: ${manual_bin}"
    fi
    LS_BIN="${manual_bin}"
    LS_HOME="$(dirname "$(dirname "${manual_bin}")")"
    LS_SETTINGS_DIR="${LS_HOME}/config"
    LS_CONF_DIR="${LS_HOME}/config/conf.d"
    LS_INSTALL_TYPE="tar"
    mkdir -p "${LS_CONF_DIR}"
    _save_state
}
