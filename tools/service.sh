#!/system/bin/sh

# ---------------------------------------------------------
# 1. KEYBOARD PROPERTY CHECK
# If none of the specific Rboard/Gboard modules are installed,
# adjust the Google Keyboard padding property.
# ---------------------------------------------------------
MOD_DIR="/data/adb/modules"

if [ ! -f "$MOD_DIR/rboard-themes_addon/system.prop" ] && \
   [ ! -f "$MOD_DIR/gboardnavbar/system.prop" ] && \
   [ ! -f "$MOD_DIR/rboard-themes/system.prop" ]; then

    # Apply the property only when the above files do NOT exist
    resetprop ro.com.google.ime.kb_pad_port_b 1.0

fi

# ---------------------------------------------------------
# 2. BOOT COMPLETION CHECK
# Wait in a loop until Android signals that booting is 100% finished.
# ---------------------------------------------------------
while [ "$(getprop sys.boot_completed | tr -d '\r')" != "1" ]; do
    sleep 1
done

# Give the system an extra 4 seconds to stabilize before applying overlays
sleep 4

# ---------------------------------------------------------
# 3. ENABLE OVERLAYS (AOSP / Custom ROM focused)
# Enable only overlays installed on this device.
# On Android 15+ (API 35+), disable legacy launcher Taskbar
# size overlays (dan.overlayd / dan.aosp) so Quickstep Recents
# gestures never stall while framework taskbar_stashed_size=1px.
# ---------------------------------------------------------
API=$(getprop ro.build.version.sdk)
INSTALLED_OVERLAYS=$(cmd overlay list 2>/dev/null)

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
        sleep 1
    fi
done
