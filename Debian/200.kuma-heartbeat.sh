#!/usr/bin/env bash
# sudo bash kuma-heartbeat.sh [install|test|status|uninstall]
# One Uptime Kuma Push monitor per machine. Rerun to change its URL.
set +x
set -euo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export LC_ALL=C
umask 077
app=kuma-heartbeat
bin=/usr/local/sbin/$app
dir=/etc/$app
units=/etc/systemd/system
cron=/etc/cron.d/$app
die() { echo "Error: $*" >&2; exit 1; }
(( EUID == 0 )) || die "Run with sudo bash $0"
systemd_host() { [[ -d /run/systemd/system ]] && command -v systemctl >/dev/null; }
validate() {
    local pattern='^https?://([a-zA-Z0-9._-]+|\[[a-fA-F0-9:]+\])(:[0-9]{1,5})?(/[a-zA-Z0-9._~-]+)*/api/push/[a-zA-Z0-9_-]+$'
    [[ $1 =~ $pattern ]] || die "Expected a full Push URL such as https://monitor.example.org/api/push/TOKEN"
}
heartbeat() {
    local url=$1 host seconds rest message reply code body
    validate "$url"
    host=$(uname -n)
    message="$host online"
    if read -r seconds rest < /proc/uptime; then
        seconds=${seconds%%.*}
        message+=" | uptime $((seconds/86400))d $((seconds/3600%24))h $((seconds/60%60))m"
    fi
    # Keep the token out of process arguments. Ignore curlrc, never follow redirects.
    reply=$(printf 'url = "%s"\n' "$url" | curl -q --config - --silent --globoff \
        --connect-timeout 5 --max-time 15 --max-filesize 65536 \
        --get --data-urlencode 'status=up' --data-urlencode "msg=$message" \
        --write-out $'\n%{http_code}') || die "Push failed (curl exit $?). Check DNS, connectivity and TLS."
    code=${reply##*$'\n'}
    body=${reply%$'\n'*}
    [[ $code == 2?? ]] || die "Kuma returned HTTP $code. Check the URL, token and monitor."
    [[ $body =~ ^[[:space:]]*\{ && $body =~ \"ok\"[[:space:]]*:[[:space:]]*true[[:space:]]*[,}] ]] ||
        die "Response did not confirm a Kuma heartbeat. Check the URL and proxy."
    echo "Kuma accepted heartbeat | $message"
}
case ${1:-install} in
    test|send)
        [[ -s $dir/url ]] || die "Install first."
        heartbeat "$(<"$dir/url")"
        exit ;;
    status)
        if systemd_host; then
            systemctl list-timers --all "$app.timer" --no-pager
            systemctl show "$app.service" -p Result -p ExecMainStatus -p ExecMainExitTimestamp
            systemctl is-active "$app.timer"
        elif [[ -f $cron ]]; then
            cat "$cron"
        else die "No schedule found."; fi
        exit ;;
    uninstall)
        if systemd_host && [[ -e $units/$app.timer ]]; then
            systemctl disable --now "$app.timer"
            systemctl stop "$app.service"
        fi
        rm -f "$cron" "$units/$app.service" "$units/$app.timer" "$dir/url" "$bin"
        rmdir "$dir" 2>/dev/null || :
        if systemd_host; then systemctl daemon-reload; fi
        echo "Local heartbeat removed. Pause or delete its monitor in Kuma."
        exit ;;
    install) ;;
    *) die "Usage: sudo bash $0 [install|test|status|uninstall]" ;;
esac
command -v curl >/dev/null || die "Install curl and CA certificates first."
if systemd_host; then
    mode=systemd
elif [[ -d /etc/cron.d ]] && { command -v cron >/dev/null || command -v crond >/dev/null; }; then
    mode=cron
else
    die "Requires systemd or a running cron daemon supporting /etc/cron.d."
fi
echo "Host: $(uname -n) | Scheduler: $mode"
read -r -s -p 'Paste the full Kuma Push URL (hidden), then press Enter: ' url
echo
url=${url%%\?*}
url=${url%/}
validate "$url"
if [[ $url == http://* ]]; then echo "Warning: HTTP exposes the token in transit. Prefer HTTPS." >&2; fi
heartbeat "$url"
install -d -m 700 "$dir"
tmp=$(mktemp -d "$dir/setup.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
printf '%s\n' "$url" > "$tmp/url"
[[ -d /usr/local/sbin ]] || install -d -m 755 /usr/local/sbin
if [[ ! $0 -ef $bin ]]; then install -m 755 "$0" "$bin"; fi
mv -f "$tmp/url" "$dir/url"
if [[ $mode == systemd ]]; then
    cat > "$tmp/service" <<EOF
[Unit]
Description=Uptime Kuma host heartbeat
Wants=network-online.target
After=network-online.target

[Service]
Type=oneshot
ExecStart=$bin send
TimeoutStartSec=22s
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
CapabilityBoundingSet=
EOF
    cat > "$tmp/timer" <<EOF
[Unit]
Description=Send a Kuma heartbeat every 30 seconds

[Timer]
OnBootSec=15s
OnUnitActiveSec=30s
AccuracySec=1s

[Install]
WantedBy=timers.target
EOF
    for ext in service timer; do install -m 644 "$tmp/$ext" "$units/$app.$ext"; done
    systemctl daemon-reload
    systemctl enable --now "$app.timer"
    systemctl start "$app.service"
    systemctl is-active --quiet "$app.timer"
    echo "Timer active. Sending every 30 seconds. Set Kuma heartbeat interval to 90 seconds."
else
    printf '* * * * * root %s send >/dev/null\n' "$bin" > "$tmp/cron"
    install -m 644 "$tmp/cron" "$cron"
    echo "Cron entry installed for every minute. Verify cron is running and set Kuma interval to 150 seconds."
fi
echo "Check with sudo $bin status"
