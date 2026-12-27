#!/bin/sh
# Dem log vietmap-h50, hoac chep log ra USB sau khi nguoi dung dong y.
# Trace chi ghi payload khi co file /tmp/vietmap-h50-route-trace.arm.

set -u
PATH=/usr/sbin:/usr/bin:/sbin:/bin:/jci/bin
export PATH

mode=${1:-}
package=${2:-}

ARM=/tmp/vietmap-h50-route-trace.arm
: > "$ARM" || exit 1

count_lines() {
    if [ -f "$1" ]; then
        wc -l < "$1" | awk '{ print $1 + 0 }'
    else
        printf '0\n'
    fi
}

count_match() {
    if [ -f "$1" ]; then
        n=$(grep -c "$2" "$1" 2>/dev/null || true)
        printf '%s\n' "${n:-0}"
    else
        printf '0\n'
    fi
}

file_state() {
    if [ -f "$1" ]; then
        printf 'co\n'
    else
        printf 'thieu\n'
    fi
}

summary() {
    trace=/tmp/vietmap-h50-route-trace.log
    cmu=/tmp/vietmap-h50-cmu.log
    frames=$(count_match "$trace" 'payload_hex=')
    commands=$(count_match "$trace" 'command=0x')
    routes=$(count_match "$cmu" 'H50_ROUTE')
    speeds=$(count_match "$cmu" 'SPEED_LIMIT')
    cmu_lines=$(count_lines "$cmu")
    trace_lines=$(count_lines "$trace")
    present=0
    for f in "$cmu" "$trace" \
             /tmp/vietmap-h50-cmu.prev.log \
             /tmp/vietmap-ble-radio/h50-route.state \
             /tmp/vietmap-ble-radio/vm_spl_live \
             /data_persist/vm_spl.txt \
             /tmp/vietmap-ble-radio/shim.json \
             /tmp/vietmap-spl-blink.log; do
        [ -f "$f" ] && present=$((present + 1))
    done
    printf 'Khung tho: %s\n' "$frames"
    printf 'Lenh trace: %s\n' "$commands"
    printf 'Dong trace: %s\n' "$trace_lines"
    printf 'Lo trinh: %s\n' "$routes"
    printf 'Gioi han toc do: %s\n' "$speeds"
    printf 'Dong log H50: %s\n' "$cmu_lines"
    printf 'File co du lieu: %s/8\n' "$present"
    printf 'Trace: %s\n' "$(file_state "$trace")"
    printf 'Log H50: %s\n' "$(file_state "$cmu")"
}

save() {
    [ -n "$package" ] && [ -d "$package" ] || { echo "USB folder missing" >&2; exit 1; }
    mount -o remount,rw "$package" 2>/dev/null || true
    stamp=$(date +%Y%m%d-%H%M%S 2>/dev/null) || stamp=unknown-time
    out="$package/h50-debug-$stamp"
    n=0
    while [ -e "$out" ]; do
        n=$((n + 1))
        out="$package/h50-debug-$stamp-$n"
    done
    mkdir "$out" || exit 1

    copy_one() {
        if [ -f "$1" ]; then
            cp "$1" "$out/$2" 2>/dev/null || echo "copy failed: $1" >> "$out/MISSING.txt"
        else
            echo "absent: $1" >> "$out/MISSING.txt"
        fi
    }

    copy_one /tmp/vietmap-h50-cmu.log h50-cmu.log
    copy_one /tmp/vietmap-h50-cmu.prev.log h50-cmu.prev.log
    copy_one /tmp/vietmap-h50-route-trace.log h50-route-trace.log
    copy_one /tmp/vietmap-ble-radio/h50-route.state h50-route.state
    copy_one /tmp/vietmap-ble-radio/vm_spl_live vm_spl_live
    copy_one /data_persist/vm_spl.txt vm_spl.txt
    copy_one /tmp/vietmap-ble-radio/shim.json shim.json
    copy_one /tmp/vietmap-spl-blink.log spl-blink.log
    summary > "$out/SUMMARY.txt"
    {
        echo "collected $(date 2>/dev/null || echo unknown-time)"
        echo "trace arm: $ARM"
        echo "folder: $out"
        echo "h50-route-trace.log contains command, header_hex, payload_hex, cipher_hex."
        echo "h50-cmu.log contains H50_ROUTE, SPEED_LIMIT and receive counters."
    } > "$out/README.txt"
    sync
    printf '%s\n' "$out"
}

case "$mode" in
    summary) summary ;;
    save) save ;;
    *)
        echo "Usage: sh h50-debug.sh summary|save <usb-folder>" >&2
        exit 2
        ;;
esac
