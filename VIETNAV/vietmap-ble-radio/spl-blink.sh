#!/bin/sh
# Chay song song voi vietmap-h50.
PATH=/usr/sbin:/usr/bin:/sbin:/bin:/jci/bin
export PATH
# Gioi han that nam o vm_spl.txt, gia tri 1..250.
# vm_spl_live la moc het han HUD, khong phai toc do. Khong doc va khong ghi file do.
# Khi gioi han doi, nhap nhay 7 lan: tat 0.5 giay, hien 0.5 giay, roi giu so moi.
# Neu H50 doi sang gioi han khac trong luc nhap nhay thi dung nhip cu.

PERSIST=${SPL_BLINK_PERSIST:-/data_persist/vm_spl.txt}
LOG=${SPL_BLINK_LOG:-/tmp/vietmap-spl-blink.log}
LOCK=${SPL_BLINK_LOCK:-/tmp/vietmap-spl-blink.lock}

mkdir "$LOCK" 2>/dev/null || exit 0
trap 'rmdir "$LOCK" 2>/dev/null || :' EXIT

log() {
    printf '%s %s\n' "$(date '+%H:%M:%S' 2>/dev/null || echo time)" "$*" >> "$LOG"
}

nap() {
    sleep 0.5 2>/dev/null && return 0
    usleep 500000 2>/dev/null && return 0
    sleep 1
}

read_limit() {
    [ -f "$PERSIST" ] || { printf '\n'; return; }
    tr -cd '0-9' < "$PERSIST" 2>/dev/null
    printf '\n'
}

# 0 la xoa bien. 1..250 la gioi han HUD chap nhan.
is_limit() {
    case "$1" in
        ''|*[!0-9]*) return 1 ;;
    esac
    [ "$1" -ge 1 ] && [ "$1" -le 250 ]
}

write_limit() {
    value=$1
    printf '%s\n' "$value" > "$PERSIST" 2>/dev/null || return 1
    ours=$value
}

# Tra ve 0 khi H50 da doi sang so khac.
# Tra ve 1 khi file van la so script vua ghi, hoac dung gioi han dang nhap nhay.
external_change() {
    now=$(read_limit)
    [ -n "$now" ] || return 1
    [ "$now" = "$ours" ] && return 1
    [ "$now" = "$target" ] && return 1
    [ "$now" = "0" ] && [ "$ours" = "0" ] && return 1
    return 0
}

blink() {
    target=$1
    log "blink $target"
    n=0
    while [ "$n" -lt 7 ]; do
        if external_change; then
            log "stop blink, file changed"
            return 1
        fi
        write_limit 0 || return 1
        nap
        if external_change; then
            log "stop blink, file changed"
            return 1
        fi
        write_limit "$target" || return 1
        nap
        n=$((n + 1))
    done
    if external_change; then
        log "stop blink, file changed"
        return 1
    fi
    write_limit "$target" || :
    log "blink done $target"
    return 0
}

: > "$LOG"
log "spl-blink start"
stable=
ours=
target=
ignored=

while :; do
    now=$(read_limit)
    if [ -z "$now" ]; then
        nap
        continue
    fi
    if ! is_limit "$now" && [ "$now" != "0" ]; then
        if [ "$now" != "$ignored" ]; then
            log "ignore $now"
            ignored=$now
        fi
        nap
        continue
    fi
    ignored=
    if [ -z "$stable" ]; then
        stable=$now
        ours=$now
        log "watch $stable"
        nap
        continue
    fi
    if [ "$now" != "$stable" ] && [ "$now" != "$ours" ]; then
        stable=$now
        ours=$now
        if is_limit "$stable"; then
            blink "$stable" || :
            now=$(read_limit)
            [ -n "$now" ] || now=$stable
            if [ "$now" = "$stable" ]; then
                ours=$stable
            elif [ "$now" = "0" ]; then
                stable=0
                ours=0
                log "limit cleared"
            elif is_limit "$now"; then
                stable=$now
                ours=$now
                blink "$stable" || :
            else
                log "ignore $now"
            fi
        else
            log "limit cleared"
        fi
    fi
    nap
done
