#!/bin/sh
# Bo cai doc lap: nhap nhay bien toc do HUD khi vm_spl.txt doi.
# Khong cai lai Android Auto, CarPlay hay vietmap-h50.
# Can bo VietMap BLE da co san tren xe.

set -u
PATH=/usr/sbin:/usr/bin:/sbin:/bin:/jci/bin
export PATH

package=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
action=menu
case "${1:-}" in
    '') ;;
    --install) action=install ;;
    --uninstall) action=uninstall ;;
    --debug) action=debug ;;
    --debug-save) action=debug-save ;;
    --check) action=check ;;
    *) printf 'Usage: sh run.sh [--install|--uninstall|--debug|--debug-save|--check]\n' >&2; exit 2 ;;
esac

dest=/data_persist/vietmap-spl-blink
start=/jci/scripts/vietmap-ble-start.sh
marker='vietmap-spl-blink/spl-blink.sh'
log=
dialog_pid=

notify() {
    [ -x /jci/tools/jci-dialog ] || return 0
    if [ -n "$dialog_pid" ]; then kill "$dialog_pid" 2>/dev/null || :; fi
    XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/tmp} /jci/tools/jci-dialog --info \
        --title='SPL BLINK' --text="$1" --no-cancel </dev/null >/dev/null 2>&1 &
    dialog_pid=$!
}

fail() {
    printf 'ERROR: %s\n' "$*" >&2
    if [ -n "$log" ]; then printf 'ERROR: %s\n' "$*" >> "$log"; fi
    notify "Loi: $*"
    exit 1
}

if [ "$action" != check ]; then
    mount -o remount,rw "$package" 2>/dev/null || true
    mkdir -p "$package/logs" 2>/dev/null || :
    log="$package/logs/spl-blink-install.log"
    printf 'SPL BLINK | %s | %s\n' "$(date)" "$action" >> "$log" 2>/dev/null || log=
fi

if [ "$action" = menu ]; then
    [ -x /jci/tools/jci-dialog ] || fail 'Khong co hop thoai. Dung --install hoac --uninstall.'
    choice=0
    XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/tmp} /jci/tools/jci-dialog --3-button-dialog \
        --title='SPL BLINK' \
        --text='Thu log H50, hoac cai nhap nhay bien toc do.\nThu log / Cai dat / Huy' \
        --ok-label='Thu log' --cancel-label='Cai dat' --button3-label='Huy' || choice=$?
    case "$choice" in
        0) action=debug ;;
        1)
            choice=0
            XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/tmp} /jci/tools/jci-dialog --3-button-dialog \
                --title='SPL BLINK' \
                --text='Nhap nhay bien toc do khi gioi han doi.\nInstall / Uninstall / Cancel' \
                --ok-label='Install' --cancel-label='Uninstall' --button3-label='Cancel' || choice=$?
            case "$choice" in
                0) action=install ;;
                1) action=uninstall ;;
                *) printf 'Cancelled.\n'; exit 0 ;;
            esac
            ;;
        *) printf 'Cancelled.\n'; exit 0 ;;
    esac
fi

if [ "$action" = check ]; then
    [ -s "$package/spl-blink.sh" ] || fail 'Thieu spl-blink.sh'
    [ -s "$package/h50-debug.sh" ] || fail 'Thieu h50-debug.sh'
    sh -n "$package/spl-blink.sh" || fail 'spl-blink.sh sai cu phap'
    sh -n "$package/h50-debug.sh" || fail 'h50-debug.sh sai cu phap'
    sh -n "$package/run.sh" || fail 'run.sh sai cu phap'
    printf 'Package OK. Khong ghi gi len xe.\n'
    exit 0
fi

[ "$(id -u)" = 0 ] || fail 'Can chay bang quyen root tren CMU.'
[ -s "$package/spl-blink.sh" ] || fail 'Thieu spl-blink.sh trong bo cai.'
sh -n "$package/spl-blink.sh" || fail 'spl-blink.sh sai cu phap.'

root_was_ro=no
jci_was_ro=no
watchdog=/sys/class/gpio/Watchdog\ Disable/value
watchdog_restore=

mount_opts() {
    awk -v want="$1" '$2 == want { print $4; exit }' /proc/mounts
}

pause_watchdog() {
    [ -e "$watchdog" ] || return 0
    watchdog_before=$(cat "$watchdog") || fail 'Khong doc duoc watchdog.'
    case "$watchdog_before" in
        1) ;;
        0)
            watchdog_restore=$watchdog_before
            printf '%s\n' 1 > "$watchdog" || fail 'Khong tat duoc watchdog.'
            [ "$(cat "$watchdog")" = 1 ] || fail 'Watchdog khong tat.'
            ;;
        *) fail 'Gia tri watchdog khong hop le.' ;;
    esac
}

restore_watchdog() {
    [ -n "$watchdog_restore" ] || return 0
    printf '%s\n' "$watchdog_restore" > "$watchdog" 2>/dev/null || :
    watchdog_restore=
}

restore_root() {
    if [ "$jci_was_ro" = yes ]; then
        mount -o remount,ro /jci 2>/dev/null || :
        jci_was_ro=no
    fi
    if [ "$root_was_ro" = yes ]; then
        mount -o remount,ro / 2>/dev/null || :
        root_was_ro=no
    fi
    restore_watchdog
}
trap 'restore_root' EXIT

need_rw_root() {
    pause_watchdog
    opts=$(mount_opts /)
    case ",$opts," in
        *,ro,*)
            mount -o remount,rw / || fail 'Khong ghi duoc phan vung he thong.'
            root_was_ro=yes
            ;;
    esac
    jci_opts=$(mount_opts /jci)
    case ",$jci_opts," in
        *,ro,*)
            mount -o remount,rw /jci || fail 'Khong ghi duoc /jci.'
            jci_was_ro=yes
            ;;
    esac
    scripts_opts=$(mount_opts /jci/scripts)
    case ",$scripts_opts," in
        *,ro,*)
            mount -o remount,rw /jci/scripts || fail 'Khong ghi duoc /jci/scripts.'
            ;;
    esac
}

stop_blink() {
    for pid in /proc/[0-9]*; do
        cmd=$(tr '\000' ' ' < "$pid/cmdline" 2>/dev/null) || continue
        case "$cmd" in
            *vietmap-spl-blink/spl-blink.sh*) kill "${pid#/proc/}" 2>/dev/null || : ;;
        esac
    done
    rm -rf /tmp/vietmap-spl-blink.lock
}

start_blink() {
    [ -f "$dest/enable" ] || return 0
    stop_blink
    sh "$dest/spl-blink.sh" </dev/null >/dev/null 2>&1 &
}

hook_start_script() {
    [ -f "$start" ] || return 1
    if grep -Fq "$marker" "$start" && grep -Fq 'vietmap-h50-route-trace.arm' "$start"; then
        return 0
    fi
    need_rw_root
    if [ ! -f "$dest/vietmap-ble-start.sh.bak" ]; then
        cp -p "$start" "$dest/vietmap-ble-start.sh.bak" || fail 'Khong sao luu duoc vietmap-ble-start.sh'
    elif grep -Fq "$marker" "$start"; then
        cat "$dest/vietmap-ble-start.sh.bak" > "$start" || fail 'Khong khoi phuc duoc vietmap-ble-start.sh truoc khi cap nhat'
    fi
    tmp="$dest/vietmap-ble-start.sh.new"
    awk -v marker="$marker" '
        { print }
        !done && $0 ~ /^export PATH/ {
            print "if [ -f /data_persist/vietmap-spl-blink/enable ] && [ -f /data_persist/" marker " ]; then"
            print "    sh /data_persist/" marker " </dev/null >/dev/null 2>&1 &"
            print "fi"
            print "if [ -f /data_persist/vietmap-spl-blink/debug-enable ]; then"
            print "    : > /tmp/vietmap-h50-route-trace.arm"
            print "fi"
            done=1
        }
        END { if (!done) exit 1 }
    ' "$start" > "$tmp" || fail 'Khong chen duoc dong khoi dong vao vietmap-ble-start.sh'
    sh -n "$tmp" || fail 'vietmap-ble-start.sh sau khi sua bi sai cu phap'
    # Ghi bang redirect. cp/mv tren CMU nay da that bai du root dang rw.
    if cat "$tmp" > "$start" 2>"$dest/write-start.err"; then
        chmod 755 "$start" 2>/dev/null || :
        [ -n "$log" ] && printf 'hooked %s\n' "$start" >> "$log"
        return 0
    fi
    why="root=$(mount_opts /) err=$(tr '\n' ' ' < "$dest/write-start.err" 2>/dev/null)"
    [ -n "$log" ] && printf 'start script write failed: %s\n' "$why" >> "$log"
    return 1
}

hook_early_script() {
    early=/data_persist/vietmap-ble-radio/early.sh
    [ -f "$early" ] || return 1
    if grep -Fq 'vietmap-spl-blink/boot.sh' "$early"; then
        return 0
    fi
    cp -p "$early" "$dest/early.sh.bak" || return 1
    cat > "$dest/boot.sh" <<'BOOT'
#!/bin/sh
# Started from early.sh. Returns immediately.
if [ -f /data_persist/vietmap-spl-blink/enable ] && [ -f /data_persist/vietmap-spl-blink/spl-blink.sh ]; then
    sh /data_persist/vietmap-spl-blink/spl-blink.sh </dev/null >/dev/null 2>&1 &
fi
if [ -f /data_persist/vietmap-spl-blink/debug-enable ]; then
    : > /tmp/vietmap-h50-route-trace.arm
fi
BOOT
    chmod 755 "$dest/boot.sh" || return 1
    awk '
        { print }
        !done && $0 ~ /^export PATH/ {
            print "# vietmap-spl-blink begin"
            print "if [ -f /data_persist/vietmap-spl-blink/boot.sh ]; then"
            print "    sh /data_persist/vietmap-spl-blink/boot.sh"
            print "fi"
            print "# vietmap-spl-blink end"
            done=1
        }
        END { if (!done) exit 1 }
    ' "$early" > "$dest/early.sh.new" || return 1
    sh -n "$dest/early.sh.new" || return 1
    cat "$dest/early.sh.new" > "$early" 2>"$dest/write-early.err" || return 1
    [ -n "$log" ] && printf 'hooked %s\n' "$early" >> "$log"
    return 0
}

unhook_start_script() {
    if [ -f "$dest/vietmap-ble-start.sh.bak" ] && [ -f "$start" ]; then
        need_rw_root
        cat "$dest/vietmap-ble-start.sh.bak" > "$start" || fail 'Khong khoi phuc duoc vietmap-ble-start.sh'
        chmod 755 "$start" 2>/dev/null || :
    fi
    if [ -f "$dest/early.sh.bak" ] && [ -f /data_persist/vietmap-ble-radio/early.sh ]; then
        cat "$dest/early.sh.bak" > /data_persist/vietmap-ble-radio/early.sh || fail 'Khong khoi phuc duoc early.sh'
    fi
}

if [ "$action" = debug ] || [ "$action" = debug-save ]; then
    [ -s "$package/h50-debug.sh" ] || fail 'Thieu h50-debug.sh'
    summary=$(sh "$package/h50-debug.sh" summary) || fail 'Khong dem duoc log H50.'
    printf '%s\n' "$summary"
    dialog_summary=$(printf '%s' "$summary" | awk 'BEGIN { first=1 } { if (!first) printf "\\n"; printf "%s", $0; first=0 }')
    if [ "$action" = debug ] && [ -x /jci/tools/jci-dialog ]; then
        choice=0
        XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/tmp} /jci/tools/jci-dialog --question \
            --title='SPL BLINK' \
            --text="$dialog_summary\\nGhi log nay vao USB?" \
            --ok-label='Ghi USB' --cancel-label='Khong' || choice=$?
        if [ "$choice" != 0 ]; then
            notify 'Khong ghi USB. Log van nam tren xe.'
            sleep 4
            printf 'Khong ghi USB.\n'
            exit 0
        fi
    elif [ "$action" = debug ]; then
        printf 'Chua ghi USB. Dung --debug-save neu muon ghi.\n'
        exit 0
    fi
    saved=$(sh "$package/h50-debug.sh" save "$package") || fail 'Thu log that bai.'
    notify "Da luu log.\\nRut USB va mang ve may."
    sleep 4
    printf 'saved %s\n' "$saved"
    exit 0
fi

if [ "$action" = install ]; then
    [ -x /data_persist/vietmap-ble-radio/vietmap-h50 ] || [ -f /data_persist/vietmap-ble-radio/vietmap-h50 ] ||
        fail 'Chua thay vietmap-h50. Cai bo VietMap BLE truoc.'
    notify 'Dang cai nhap nhay bien toc do.\nDung rut USB.'
    mkdir -p "$dest" || fail 'Khong tao duoc /data_persist/vietmap-spl-blink'
    cp "$package/spl-blink.sh" "$dest/spl-blink.sh" || fail 'Khong chep duoc spl-blink.sh'
    chmod 755 "$dest/spl-blink.sh"
    : > "$dest/enable"
    : > "$dest/debug-enable"
    : > /tmp/vietmap-h50-route-trace.arm
    if hook_start_script; then
        hooked=start
    elif hook_early_script; then
        hooked=early
    else
        fail 'Khong gan duoc khoi dong. Xem E:\\logs\\spl-blink-install.log'
    fi
    start_blink
    sync
    if [ "$hooked" = start ]; then
        msg='Da cai. Nhap nhay dang chay.\nSau khi khoi dong lai xe, script tu chay lai.\nLog: /tmp/vietmap-spl-blink.log'
    else
        msg='Da cai. Nhap nhay dang chay.\nKhoi dong lai se chay qua early.sh.\nLog: /tmp/vietmap-spl-blink.log'
    fi
    printf '%s\n' "$msg" >> "$log" 2>/dev/null || :
    notify "$msg"
    sleep 4
    printf '%s\n' "$msg"
    exit 0
fi

notify 'Dang go nhap nhay bien toc do.'
stop_blink
unhook_start_script
rm -rf "$dest"
sync
notify 'Da go nhap nhay bien toc do.'
sleep 4
printf 'Da go.\n'
exit 0
