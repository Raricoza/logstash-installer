#!/usr/bin/env bash
# test.sh — connection pre-flight and logstash config validation

# ── Result banner ──────────────────────────────────────────────────────────────

_print_result() {
    local label="${1}" result="${2}" detail="${3:-}"
    local color reset
    if [[ "${result}" == "PASS" ]]; then
        color="${_C_GREEN:-}"
    else
        color="${_C_RED:-}"
    fi
    reset="${_C_RESET:-}"

    echo ""
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo -e "  ${label}: ${color}${result}${reset}"
    [[ -n "${detail}" ]] && echo "  ${detail}"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo ""
}

# ── Connection test ────────────────────────────────────────────────────────────

test_connection() {
    local url="${LS_CONN_URL:-}"
    local auth_type="${LS_CONN_AUTH_TYPE:-}"

    [[ -z "${url}" ]] && die "LS_CONN_URL is not set. Run do_configure first."

    info "Testing connection to ${url} ..."

    # Build curl args — output only the HTTP status code
    local curl_args=(-sf --max-time 15 --output /dev/null --write-out "%{http_code}")

    case "${auth_type}" in
        apikey)
            [[ -z "${LS_CONN_API_KEY:-}" ]] && die "LS_CONN_API_KEY is not set."
            # Elasticsearch expects: Authorization: ApiKey <base64(id:key)>
            local encoded_key
            encoded_key=$(printf '%s' "${LS_CONN_API_KEY}" | base64 | tr -d '\n')
            curl_args+=(-H "Authorization: ApiKey ${encoded_key}")
            ;;
        userpass)
            [[ -z "${LS_CONN_USER:-}" ]] && die "LS_CONN_USER is not set."
            curl_args+=(-u "${LS_CONN_USER}:${LS_CONN_PASS:-}")
            ;;
        *)
            die "Unknown auth type '${auth_type}'. Expected apikey or userpass."
            ;;
    esac

    # Optional CA cert for self-managed TLS
    if [[ -n "${LS_CONN_SSL_CA:-}" ]]; then
        [[ -f "${LS_CONN_SSL_CA}" ]] || die "CA cert not found: ${LS_CONN_SSL_CA}"
        curl_args+=(--cacert "${LS_CONN_SSL_CA}")
    fi

    local http_code
    http_code=$(curl "${curl_args[@]}" "${url}/" 2>/dev/null) || {
        _print_result "CONNECTION TEST" "FAIL" \
            "Could not reach ${url} — check hostname, port, and network connectivity."
        exit 1
    }

    case "${http_code}" in
        200)
            _print_result "CONNECTION TEST" "PASS" "Connected to ${url} (HTTP ${http_code})"
            ;;
        401)
            _print_result "CONNECTION TEST" "FAIL" \
                "Authentication failed (HTTP 401) — check your credentials."
            exit 1
            ;;
        403)
            _print_result "CONNECTION TEST" "FAIL" \
                "Authorization denied (HTTP 403) — the credentials are valid but lack the required permissions."
            exit 1
            ;;
        407)
            _print_result "CONNECTION TEST" "FAIL" \
                "Proxy authentication required (HTTP 407) — configure proxy credentials."
            exit 1
            ;;
        000)
            _print_result "CONNECTION TEST" "FAIL" \
                "No response from ${url} — check the URL, firewall rules, and TLS settings."
            exit 1
            ;;
        *)
            _print_result "CONNECTION TEST" "FAIL" \
                "Unexpected HTTP ${http_code} from ${url}."
            exit 1
            ;;
    esac
}

# ── Config validation ──────────────────────────────────────────────────────────

run_test() {
    local pipeline_file="${1}"
    local settings_dir="${2}"

    if [[ -z "${LS_BIN:-}" ]] || [[ ! -x "${LS_BIN}" ]]; then
        die "LS_BIN is not set or not executable. Source ~/.logstash-installer.env first."
    fi

    info "Validating Logstash configuration (logstash --config.test_and_exit)..."

    local cmd=("${LS_BIN}" "--config.test_and_exit" "-f" "${pipeline_file}")
    if [[ -n "${settings_dir}" ]]; then
        cmd+=("--path.settings" "${settings_dir}")
    fi

    local output exit_code
    output=$("${cmd[@]}" 2>&1)
    exit_code=$?

    if [[ ${exit_code} -eq 0 ]]; then
        _print_result "CONFIG VALIDATION" "PASS" "Pipeline config is valid: ${pipeline_file}"
        print_next_steps "${pipeline_file}"
    else
        echo ""
        echo "${output}"
        _print_result "CONFIG VALIDATION" "FAIL" \
            "Review the Logstash output above. Pipeline: ${pipeline_file}"
        exit 1
    fi
}

print_next_steps() {
    local pipeline_file="${1}"

    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "  Next steps"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

    if [[ "${LS_INSTALL_TYPE:-}" == "package" ]]; then
        echo ""
        echo "  Start and enable Logstash (systemd):"
        echo "    sudo systemctl enable --now logstash"
        echo ""
        echo "  Check status:"
        echo "    sudo systemctl status logstash"
        echo ""
        echo "  View logs:"
        echo "    sudo journalctl -u logstash -f"
    else
        echo ""
        echo "  Start Logstash manually:"
        echo "    ${LS_BIN} -f ${pipeline_file}"
        echo ""
        echo "  Or specify settings directory:"
        echo "    ${LS_BIN} -f ${pipeline_file} --path.settings ${LS_HOME}/config"
    fi

    echo ""
    echo "  Pipeline config: ${pipeline_file}"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo ""
}
