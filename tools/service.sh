#!/system/bin/sh

# ---------------------------------------------------------
# 1. KEYBOARD PROPERTY CHECK
# If none of the specific Rboard/Gboard modules are installed,
# adjust the Google Keyboard padding property.
# ---------------------------------------------------------
MOD_DIR="/data/adb/modules"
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
# 2. BOOT & OVERLAY SERVICE READINESS CHECK
# Wait until boot completes AND OverlayManagerService finishes
# registering user-0 overlays before enabling them.
# ---------------------------------------------------------
while [ "$(getprop sys.boot_completed | tr -d '\r')" != "1" ]; do
    sleep 1
done

tries=0
INSTALLED_OVERLAYS=""
while [ "$tries" -lt 60 ]; do
    INSTALLED_OVERLAYS=$(cmd overlay list 2>/dev/null)
    case "$INSTALLED_OVERLAYS" in
        *com.android.internal.systemui.navobar.gestural*|*com.dan.overlayi*|*dan.overlaya*)
            break
            ;;
    esac
    tries=$((tries + 1))
    sleep 1
done
[ -z "$INSTALLED_OVERLAYS" ] && INSTALLED_OVERLAYS=$(cmd overlay list 2>/dev/null)

# ---------------------------------------------------------
# 3. ENABLE & PRIORITIZE OVERLAYS (AOSP / Custom ROM focused)
# Enable only overlays installed on this device.
# On Android 15+ (API 35+), disable legacy launcher Taskbar
# size overlays (dan.overlayd / dan.aosp) so Quickstep Recents
# gestures never stall while framework taskbar_stashed_size=1px.
# ---------------------------------------------------------
API=$(getprop ro.build.version.sdk)

OVERLAYS="
com.android.internal.systemui.navobar.gestural
com.android.internal.systemui.navbar.transparent
com.dan.overlayi
dan.overlaya
dan.overlayb
dan.overlayd
dan.aosp
dan.overlayf
dan.overlayg
"

for overlay in $OVERLAYS; do
    if [ "$API" -ge 35 ] && { [ "$overlay" = "dan.overlayd" ] || [ "$overlay" = "dan.aosp" ]; }; then
        cmd overlay disable "$overlay" >/dev/null 2>&1
        continue
    fi
    if echo "$INSTALLED_OVERLAYS" | grep -qE "(^|[[:space:]])${overlay}([[:space:]]|$)"; then
        cmd overlay enable "$overlay" >/dev/null 2>&1
        cmd overlay set-priority "$overlay" highest >/dev/null 2>&1
    fi
done
