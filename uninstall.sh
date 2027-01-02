#!/system/bin/sh

BACK_BACKUP="/data/adb/HideNavBar_back_backup.sh"

restore_side() {
    local side="$1"
    local managed="$2"
    local orig="$3"
    local key="back_gesture_inset_scale_${side}"
    [ "$managed" = true ] || return 0
    local cur
    cur=$(settings get secure "$key" 2>/dev/null | tr -d '\r')
    # Only restore if the module's -1 sentinel is still set
    if [ "$cur" = "-1" ]; then
        if [ "$orig" = "__UNSET__" ] || [ -z "$orig" ]; then
            settings delete secure "$key" >/dev/null 2>&1
        else
            settings put secure "$key" "$orig" >/dev/null 2>&1
        fi
    fi
}

if [ -f "$BACK_BACKUP" ]; then
    MANAGED_LEFT=false
    MANAGED_RIGHT=false
    ORIG_LEFT="__UNSET__"
    ORIG_RIGHT="__UNSET__"
    . "$BACK_BACKUP"
    restore_side "left" "$MANAGED_LEFT" "$ORIG_LEFT"
    restore_side "right" "$MANAGED_RIGHT" "$ORIG_RIGHT"
    rm -f "$BACK_BACKUP"
fi
