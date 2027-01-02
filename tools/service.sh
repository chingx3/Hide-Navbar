#!/system/bin/sh

# ---------------------------------------------------------
# 1. KEYBOARD PROPERTY CHECK
# If none of the specific Rboard/Gboard modules are installed,
# adjust the Google Keyboard padding property.
# ---------------------------------------------------------
MOD_DIR="/data/adb/modules"
SCRIPT_DIR="${0%/*}"
[ -d "$SCRIPT_DIR/system/app" ] || SCRIPT_DIR="$MOD_DIR/HideNavBar"

RESETPROP=$(command -v resetprop 2>/dev/null)
[ -z "$RESETPROP" ] && [ -x /data/adb/ksu/bin/resetprop ] && RESETPROP=/data/adb/ksu/bin/resetprop
[ -z "$RESETPROP" ] && [ -x /data/adb/magisk/resetprop ] && RESETPROP=/data/adb/magisk/resetprop

if [ -n "$RESETPROP" ] && \
   [ ! -f "$MOD_DIR/rboard-themes_addon/system.prop" ] && \
   [ ! -f "$MOD_DIR/gboardnavbar/system.prop" ] && \
   [ ! -f "$MOD_DIR/rboard-themes/system.prop" ]; then
    "$RESETPROP" ro.com.google.ime.kb_pad_port_b 1.0
fi

# ---------------------------------------------------------
# 2. BOOT COMPLETION CHECK
# Wait until Android signals that booting is complete.
# ---------------------------------------------------------
while [ "$(getprop sys.boot_completed | tr -d '\r')" != "1" ]; do
    sleep 1
done

# ---------------------------------------------------------
# 3. BUILD EXPECTED OVERLAY LIST FROM INSTALLED APKS
# ---------------------------------------------------------
API=$(getprop ro.build.version.sdk)
EXPECTED=""
[ -d "$SCRIPT_DIR/system/app/NavigationBarModeGestura" ] && EXPECTED="$EXPECTED com.android.internal.systemui.navobar.gestural"
[ -d "$SCRIPT_DIR/system/app/HTK" ] && EXPECTED="$EXPECTED com.dan.overlayi"
[ -d "$SCRIPT_DIR/system/app/HP" ] && EXPECTED="$EXPECTED dan.overlaya"
[ -d "$SCRIPT_DIR/system/app/HKB" ] && EXPECTED="$EXPECTED dan.overlayb"
[ -d "$SCRIPT_DIR/system/app/PH" ] && EXPECTED="$EXPECTED dan.overlayf"
[ -d "$SCRIPT_DIR/system/app/HL" ] && EXPECTED="$EXPECTED dan.overlayg"
if [ "$API" -lt 35 ]; then
    [ -d "$SCRIPT_DIR/system/app/P" ] && EXPECTED="$EXPECTED dan.overlayd"
    [ -d "$SCRIPT_DIR/system/app/L" ] && EXPECTED="$EXPECTED dan.aosp"
fi

# ---------------------------------------------------------
# 4. WAIT FOR OVERLAYMANAGERSERVICE & ENABLE ALL EXPECTED OVERLAYS
# Re-checks overlay list up to 60s so late-registering overlays
# are never missed on slower or post-update boots.
# ---------------------------------------------------------
if [ "$API" -ge 35 ]; then
    cmd overlay disable dan.overlayd >/dev/null 2>&1
    cmd overlay disable dan.aosp >/dev/null 2>&1
fi

tries=0
while [ "$tries" -lt 60 ]; do
    INSTALLED_OVERLAYS=$(cmd overlay list 2>/dev/null)
    ALL_READY=true

    for overlay in $EXPECTED; do
        if echo "$INSTALLED_OVERLAYS" | grep -qE "(^|[[:space:]])${overlay}([[:space:]]|$)"; then
            if ! echo "$INSTALLED_OVERLAYS" | grep -qE "^\[x\][[:space:]]+${overlay}([[:space:]]|$)"; then
                cmd overlay enable "$overlay" >/dev/null 2>&1
            fi
            cmd overlay set-priority "$overlay" highest >/dev/null 2>&1
        else
            ALL_READY=false
        fi
    done

    if echo "$INSTALLED_OVERLAYS" | grep -qE "(^|[[:space:]])com\.android\.internal\.systemui\.navbar\.transparent([[:space:]]|$)"; then
        cmd overlay enable com.android.internal.systemui.navbar.transparent >/dev/null 2>&1
    fi

    if [ "$ALL_READY" = true ]; then
        break
    fi

    tries=$((tries + 1))
    sleep 1
done
