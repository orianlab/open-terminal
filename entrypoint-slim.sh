#!/bin/sh
set -e

# ============================================================================
#  Open Terminal — Hardened Entrypoint (Slim & Alpine)
# ============================================================================
#
#  This entrypoint is shared by both the slim (Debian) and Alpine images.
#  It handles:
#    1. Docker-secrets support (_FILE env vars)
#    2. Home directory permissions & dotfile seeding
#    3. Network egress filtering (iptables + dnsmasq whitelist)
#
#  What it does NOT do (by design):
#    ✘  No runtime apt/pip package installation
#    ✘  No Docker socket detection
#    ✘  No sudo — privilege drop uses gosu (Debian) or su-exec (Alpine)
#
# ============================================================================


# ── Helper: Docker-secrets _FILE resolution ────────────────────────────────
#
# Follows the convention from the official PostgreSQL image.
# If OPEN_TERMINAL_API_KEY_FILE is set, its contents become the key.
#
file_env() {
    local var="$1"
    local fileVar="${var}_FILE"
    local def="${2:-}"

    local val="$def"
    eval local currentVal="\${$var:-}"
    eval local fileVal="\${$fileVar:-}"
    eval local varIsSet="\${$var+set}"
    eval local fileIsSet="\${$fileVar+set}"

    if [ "$varIsSet" = "set" ] && [ "$fileIsSet" = "set" ]; then
        printf >&2 'error: both %s and %s are set (but are exclusive)\n' "$var" "$fileVar"
        exit 1
    fi

    if [ -n "$currentVal" ]; then
        val="$currentVal"
    elif [ -n "$fileVal" ]; then
        val="$(cat "$fileVal")"
    fi

    export "$var"="$val"
    unset "$fileVar"
}

file_env 'OPEN_TERMINAL_API_KEY'


# ── Helper: drop privileges to configured user ────────────────────────────
#
# Detects gosu (Debian) vs su-exec (Alpine) automatically.
# Both do the same thing: exec a command as a different user.
#
ORIAN_USER="${ORIAN_USER:?ORIAN_USER must be configured}"
ORIAN_UID="${ORIAN_UID:?ORIAN_UID must be configured}"
ORIAN_GID="${ORIAN_GID:?ORIAN_GID must be configured}"
ORIAN_HOME="${HOME:-/home/${ORIAN_USER}}"

drop_to_user() {
    if command -v gosu >/dev/null 2>&1; then
        exec gosu "${ORIAN_UID}:${ORIAN_GID}" "$@"
    elif command -v su-exec >/dev/null 2>&1; then
        exec su-exec "${ORIAN_UID}:${ORIAN_GID}" "$@"
    else
        exec "$@"
    fi
}


# ── Home directory setup ──────────────────────────────────────────────────
#
# When the configured home directory is bind-mounted empty, Docker doesn't
# populate it with the image contents. We seed essential dotfiles so bash
# works properly.
#
fix_home() {
    local home="${ORIAN_HOME}"

    local owner_uid
    owner_uid=$(stat -c '%u' "$home" 2>/dev/null) || owner_uid=$(stat -f '%u' "$home" 2>/dev/null) || owner_uid=""

    if [ "$owner_uid" != "${ORIAN_UID}" ]; then
        chown -R "${ORIAN_UID}:${ORIAN_GID}" "$home" 2>/dev/null || true
    fi

    if [ ! -f "$home/.bashrc" ]; then
        if [ -f /etc/skel/.bashrc ]; then
            cp /etc/skel/.bashrc "$home/.bashrc" 2>/dev/null || true
        fi
    fi
    if [ ! -f "$home/.profile" ]; then
        if [ -f /etc/skel/.profile ]; then
            cp /etc/skel/.profile "$home/.profile" 2>/dev/null || true
        fi
    fi

    mkdir -p "$home/.local/bin"
    chown -R "${ORIAN_UID}:${ORIAN_GID}" "$home" 2>/dev/null || true
}


# ── Network egress filtering ──────────────────────────────────────────────
#
#   OPEN_TERMINAL_ALLOWED_DOMAINS unset    → full internet access
#   OPEN_TERMINAL_ALLOWED_DOMAINS=""       → block ALL outbound traffic
#   OPEN_TERMINAL_ALLOWED_DOMAINS="a,b"    → DNS whitelist via dnsmasq
#
# When restricted, a local dnsmasq resolves only whitelisted domains.
# iptables blocks all other outbound traffic. CAP_NET_ADMIN is then
# permanently dropped so the rules can't be undone from inside.
#
setup_egress_firewall() {
    if ! command -v iptables >/dev/null 2>&1; then
        echo "ERROR: iptables is required for egress filtering" >&2
        exit 1
    fi

    iptables -F OUTPUT 2>/dev/null || true

    UPSTREAM_DNS=$(grep -m1 '^nameserver' /etc/resolv.conf | awk '{print $2}')
    UPSTREAM_DNS="${UPSTREAM_DNS:-8.8.8.8}"

    if [ -z "$OPEN_TERMINAL_ALLOWED_DOMAINS" ]; then
        echo "Egress: blocking ALL outbound traffic"
    else
        echo "Egress: DNS whitelist — $OPEN_TERMINAL_ALLOWED_DOMAINS"

        ipset create allowed hash:ip -exist

        mkdir -p /etc/dnsmasq.d
        {
            echo "user=dnsmasq"
            echo "no-resolv"
            echo "no-hosts"
            echo "listen-address=127.0.0.1"
            echo "port=53"
            echo "address=/#/"

            echo "$OPEN_TERMINAL_ALLOWED_DOMAINS" | tr ',' '\n' | while read -r domain; do
                domain=$(echo "$domain" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
                [ -z "$domain" ] && continue
                domain="${domain#\*.}"
                echo "server=/${domain}/${UPSTREAM_DNS}"
                echo "ipset=/${domain}/allowed"
                echo "  ✓ ${domain} (+ subdomains)" >&2
            done
        } > /etc/dnsmasq.d/egress.conf

        dnsmasq --conf-file=/etc/dnsmasq.d/egress.conf
        echo "dnsmasq started (upstream: ${UPSTREAM_DNS})"

        echo "nameserver 127.0.0.1" > /etc/resolv.conf

        for protocol in udp tcp; do
            iptables -A OUTPUT -p "$protocol" -m conntrack --ctdir ORIGINAL \
                --ctorigdst "$UPSTREAM_DNS" --ctorigdstport 53 \
                -m owner --uid-owner dnsmasq -j ACCEPT
            iptables -A OUTPUT -p "$protocol" -m conntrack --ctdir ORIGINAL \
                --ctorigdst 127.0.0.1 --ctorigdstport 53 -j ACCEPT
        done
    fi

    for protocol in udp tcp; do
        iptables -A OUTPUT -p "$protocol" -m conntrack --ctdir ORIGINAL \
            --ctorigdstport 53 -j DROP
    done
    iptables -A OUTPUT -o lo -d "$UPSTREAM_DNS" -j DROP
    iptables -A OUTPUT -o lo -j ACCEPT
    iptables -A OUTPUT -m state --state ESTABLISHED,RELATED -j ACCEPT
    if [ -n "$OPEN_TERMINAL_ALLOWED_DOMAINS" ]; then
        iptables -A OUTPUT -m set --match-set allowed dst -j ACCEPT
    fi
    iptables -A OUTPUT -j DROP
    ip6tables -F OUTPUT
    ip6tables -A OUTPUT -o lo -j ACCEPT
    ip6tables -A OUTPUT -m state --state ESTABLISHED,RELATED -j ACCEPT
    ip6tables -A OUTPUT -j DROP

    echo "Egress firewall active — dropping CAP_NET_ADMIN permanently"
}


# ============================================================================
#  Main
# ============================================================================

export HOME="${ORIAN_HOME}"
export USER="${ORIAN_USER}"
export PATH="${HOME}/.local/bin:${PATH}"

mkdir -p "$HOME" "$HOME/.local/bin"

fix_home

if [ "${OPEN_TERMINAL_ALLOWED_DOMAINS+set}" = "set" ]; then
    setup_egress_firewall
    exec capsh --drop=cap_net_admin --user="${ORIAN_UID}:${ORIAN_GID}" -- -c 'exec open-terminal "$@"' -- "$@"
else
    drop_to_user open-terminal "$@"
fi