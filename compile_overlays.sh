#!/system/bin/sh

export TMPDIR=/data/local/tmp

# Handle MODPATH location dynamically
if [ -d "/data/adb/modules_update/HideNavBar" ]; then
    MODPATH="/data/adb/modules_update/HideNavBar"
elif [ -d "/data/adb/modules/HideNavBar" ]; then
    MODPATH="/data/adb/modules/HideNavBar"
else
    echo "Error: HideNavBar module not found in /modules or /modules_update!"
    exit 1
fi

# Load saved WebUI configurations
if [ -f /data/adb/HideNavBar_config.sh ]; then
    . /data/adb/HideNavBar_config.sh
else
    echo "Configuration file /data/adb/HideNavBar_config.sh not found!"
    exit 1
fi

# Safe fallbacks in case config keys are missing or empty
BH=${BH:-0.0}
FH=${FH:-0.0}
GS=${GS:-18.0}
HKB=${HKB:-false}
DBG=${DBG:-false}
SD=${SD:-b}

# Determine AAPT version to use first so the function can utilize it
chmod +x "$MODPATH"/tools/*
if "$MODPATH"/tools/aapt2 version >/dev/null 2>&1; then
    AAPT="aapt2"
elif "$MODPATH"/tools/aapt264 version >/dev/null 2>&1; then
    AAPT="aapt264"
else
    echo "Error: No compatible aapt2/aapt264 binary found!"
    exit 1
fi

# Determine Zipalign binary
if [ -f "$MODPATH/tools/zipalign" ]; then
    ZIPALIGN="$MODPATH/tools/zipalign"
elif [ -f "$MODPATH/tools/zipalign32" ]; then
    ZIPALIGN="$MODPATH/tools/zipalign32"
else
    ZIPALIGN=zipalign
fi

API=$(getprop ro.build.version.sdk)

# Check if PackageManager is ready (may be unavailable when flashing in recovery)
PM_READY=false
if pm path android >/dev/null 2>&1; then
    PM_READY=true
fi

pkg_installed() {
    if ! $PM_READY; then
        return 0
    fi
    pm path "$1" >/dev/null 2>&1
}

# Helper function to compile, zipalign (16KB aligned), and sign an overlay package
compile_and_sign_overlay() {
    # POSIX Parameter Map:
    # $1 = src_dir, $2 = unsigned_apk, $3 = signed_apk_destination, $4 = compile_out

    # Compile resources
    "$MODPATH"/tools/"$AAPT" compile -v --dir "$MODPATH"/Mods/"$1"/res -o "$MODPATH"/"$4" || return 1

    # Link resources against framework matching device target SDK
    "$MODPATH"/tools/"$AAPT" link -v --no-resource-deduping -o "$MODPATH"/"$2" \
        -I /system/framework/framework-res.apk \
        --min-sdk-version 29 \
        --target-sdk-version "$API" \
        --manifest "$MODPATH"/Mods/"$1"/AndroidManifest.xml \
        "$MODPATH"/"$4"/* || return 1

    # Align binary (16KB boundary for Android 15/16/17 compatibility)
    "$ZIPALIGN" -f -p 16 "$MODPATH"/"$2" "$MODPATH"/aligned.apk && \
        mv -f "$MODPATH"/aligned.apk "$MODPATH"/"$2" || return 1

    # Resolve the zipsigner jar once for both API levels
    local JAR
    JAR=$(ls "$MODPATH"/tools/zipsigner*.jar 2>/dev/null | head -n 1)

    # Sign APK package OR move to destination if signing is bypassed
    if [ "$API" -ge 30 ]; then
        /apex/com.android.art/bin/dalvikvm -Djava.io.tmpdir="$TMPDIR" -Xnoimage-dex2oat -cp "$JAR" com.topjohnwu.utils.ZipSigner "$MODPATH"/"$2" "$MODPATH"/"$3" 2>/dev/null \
        || dalvikvm -Djava.io.tmpdir="$TMPDIR" -Xnoimage-dex2oat -cp "$JAR" com.topjohnwu.utils.ZipSigner "$MODPATH"/"$2" "$MODPATH"/"$3" || return 1
    elif [ "$API" -eq 29 ] && [ "$2" = "unsigned.apk" ]; then
        # Legacy signing for Android 10 gestural overlays
        dalvikvm -Djava.io.tmpdir="$TMPDIR" -Xnoimage-dex2oat -cp "$JAR" com.topjohnwu.utils.ZipSigner "$MODPATH"/"$2" "$MODPATH"/"$3" || return 1
    else
        mv -f "$MODPATH"/"$2" "$MODPATH"/"$3" || return 1
    fi

    return 0
}

# Prepare clean directories
rm -rf "$MODPATH"/unsigned*.apk "$MODPATH"/aligned.apk
rm -rf "$MODPATH"/compiled*
rm -rf "$MODPATH"/system/app
mkdir -p "$MODPATH"/system/app

rm -rf "$MODPATH"/Mods/Qtmp "$MODPATH"/Mods/HPS1tmp "$MODPATH"/Mods/HPS2tmp
mkdir -p "$MODPATH"/Mods/Qtmp
cp -rf "$MODPATH"/Mods/QS/* "$MODPATH"/Mods/Qtmp/

# Target XML dimension resource path
RES="$MODPATH"/Mods/Qtmp/res/values/dimens.xml

if [ "$API" -ge 29 ]; then
    # Compute taskbar_stashed_size:
    # On Android 15+ (API 35+), unified Taskbar requires height > 0 (sideHint=BOTTOM)
    # or Quickstep LauncherSwipeHandlerV2 stalls on LAST_TASK when cancelling Recents.
    # Using literal 1px keeps it to 1 physical pixel across all screen densities.
    if [ "$BH" = "0" ] || [ "$BH" = "0.0" ]; then
        if [ "$API" -ge 35 ]; then
            TBS="1px"
        else
            TBS="0.0dp"
        fi
    else
        TBS="${BH}dp"
    fi

    # Larger bottom gesture area (Android 14+): zero only when bottom gestures are disabled
    case "$GS" in
        0|0.0|0.00|0.000) LGH="0.0dp" ;;
        *) LGH="80.0dp" ;;
    esac

    if [ "$API" -lt 32 ]; then
        sed -i '/taskbar_stashed_size/d' "$RES"
    fi
    if [ "$API" -lt 34 ]; then
        sed -i '/config_navBarDefaultTransparent/d' "$MODPATH"/Mods/Qtmp/res/values/bools.xml
        sed -i '/navigation_bar_gesture_larger_height/d' "$RES"
    fi

    # Two-pass placeholder replacement to guarantee zero cross-collisions
    sed -i -e "s/0\.3/__BH__/g" -e "s/0\.1/__FH__/g" -e "s/0\.2/__GS__/g" -e "s/0\.4dp/__TBS__/g" -e "s/0\.5dp/__LGH__/g" "$RES"
    sed -i -e "s/__BH__/$BH/g" -e "s/__FH__/$FH/g" -e "s/__GS__/$GS/g" -e "s/__TBS__/$TBS/g" -e "s/__LGH__/$LGH/g" "$RES"

    for config in sw900dp sw600dp 440dpi xhdpi xxhdpi xxxhdpi; do
        mkdir -p "$MODPATH"/Mods/Qtmp/res/values-${config}/
        cp -rf "$RES" "$MODPATH"/Mods/Qtmp/res/values-${config}/
    done

    mkdir -p "$MODPATH"/system/app/NavigationBarModeGestura/ "$MODPATH"/compiled
    compile_and_sign_overlay "Qtmp" "unsigned.apk" "system/app/NavigationBarModeGestura/NavigationBarModeGesturalOverlay.apk" "compiled" || { echo "Failed to compile Qtmp"; exit 1; }

    # Legacy Android 10-14 (API < 35) AOSP / Pixel Launcher overlays:
    # Copy to temporary folders so source templates in Mods/HPS* are never mutated in-place,
    # and only compile for launchers actually installed on this ROM.
    if [ "$API" -lt 35 ]; then
        if pkg_installed "com.google.android.apps.nexuslauncher"; then
            cp -rf "$MODPATH"/Mods/HPS1 "$MODPATH"/Mods/HPS1tmp
            sed -i -e "s/0\.2/__BH__/g" -e "s/0\.1/__FH__/g" "$MODPATH"/Mods/HPS1tmp/res/values/dimens.xml
            sed -i -e "s/__BH__/$BH/g" -e "s/__FH__/$FH/g" "$MODPATH"/Mods/HPS1tmp/res/values/dimens.xml
            mkdir -p "$MODPATH"/Mods/HPS1tmp/res/values-sw600dp-land/ "$MODPATH"/system/app/P/ "$MODPATH"/compiled2
            cp -rf "$MODPATH"/Mods/HPS1tmp/res/values/dimens.xml "$MODPATH"/Mods/HPS1tmp/res/values-sw600dp-land/
            compile_and_sign_overlay "HPS1tmp" "unsigned2.apk" "system/app/P/Pixel.apk" "compiled2" || { echo "Failed to compile HPS1"; exit 1; }
        fi
        if pkg_installed "com.android.launcher3"; then
            cp -rf "$MODPATH"/Mods/HPS2 "$MODPATH"/Mods/HPS2tmp
            sed -i -e "s/0\.2/__BH__/g" -e "s/0\.1/__FH__/g" "$MODPATH"/Mods/HPS2tmp/res/values/dimens.xml
            sed -i -e "s/__BH__/$BH/g" -e "s/__FH__/$FH/g" "$MODPATH"/Mods/HPS2tmp/res/values/dimens.xml
            mkdir -p "$MODPATH"/Mods/HPS2tmp/res/values-sw600dp-land/ "$MODPATH"/system/app/L/ "$MODPATH"/compiled3
            cp -rf "$MODPATH"/Mods/HPS2tmp/res/values/dimens.xml "$MODPATH"/Mods/HPS2tmp/res/values-sw600dp-land/
            compile_and_sign_overlay "HPS2tmp" "unsigned3.apk" "system/app/L/L3.apk" "compiled3" || { echo "Failed to compile HPS2"; exit 1; }
        fi
    else
        echo "API $API: Using framework taskbar_stashed_size=$TBS (skipping HPS1/HPS2 to preserve Taskbar/Recents animations)."
    fi

    if [ "$HKB" = true ]; then
        mkdir -p "$MODPATH"/system/app/HTK/ "$MODPATH"/compiled9
        compile_and_sign_overlay "HKBT" "unsigned9.apk" "system/app/HTK/HTK.apk" "compiled9" || { echo "Failed to compile HKBT"; exit 1; }
    fi

    # Copy AOSP / Pixel pill-hiding overlays only when their target launcher/package is installed
    for var in "$VAR3" "$VAR4" "$VAR5"; do
        case "$var" in
            a|Q|QS|Qtmp|"") continue ;;
            PH) pkg_installed "com.google.android.apps.nexuslauncher" || continue ;;
            HL) pkg_installed "com.android.launcher3" || continue ;;
        esac
        if [ -d "$MODPATH"/Mods/"$var" ]; then
            mkdir -p "$MODPATH"/system/app/"$var"
            cp -rf "$MODPATH"/Mods/"$var"/. "$MODPATH"/system/app/"$var"/ 2>/dev/null
        fi
    done

    if [ "$HKB" = true ] && [ -d "$MODPATH"/Mods/HKB ]; then
        mkdir -p "$MODPATH"/system/app/HKB
        cp -rf "$MODPATH"/Mods/HKB/. "$MODPATH"/system/app/HKB/ 2>/dev/null
    fi
fi

# Clean up temporary build folders
rm -rf "$MODPATH"/compiled*
rm -rf "$MODPATH"/unsigned*.apk "$MODPATH"/aligned.apk
rm -rf "$MODPATH"/Mods/Qtmp "$MODPATH"/Mods/HPS1tmp "$MODPATH"/Mods/HPS2tmp

# Apply dynamic (rebootless) back gesture configuration
if [ "$DBG" = true ]; then
    if [ "$SD" = "l" ]; then
        settings put secure back_gesture_inset_scale_left -1 >/dev/null 2>&1
        settings delete secure back_gesture_inset_scale_right >/dev/null 2>&1
    else
        settings put secure back_gesture_inset_scale_left -1 >/dev/null 2>&1
        settings put secure back_gesture_inset_scale_right -1 >/dev/null 2>&1
    fi
else
    settings delete secure back_gesture_inset_scale_left >/dev/null 2>&1
    settings delete secure back_gesture_inset_scale_right >/dev/null 2>&1
fi

echo "Compilation completed successfully!"
exit 0
