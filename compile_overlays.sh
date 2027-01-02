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

CONFIG_FILE="${1:-/data/adb/HideNavBar_config.sh}"
if [ -f "$CONFIG_FILE" ]; then
    . "$CONFIG_FILE"
else
    echo "Configuration file $CONFIG_FILE not found!"
    exit 1
fi

# Safe fallbacks in case config keys are missing or empty
BH=${BH:-0.0}
FH=${FH:-0.0}
GS=${GS:-18.0}
HKB=${HKB:-false}
DBG=${DBG:-false}
SD=${SD:-b}
GCAM=${GCAM:-false}
VAR3=${VAR3:-a}
VAR4=${VAR4:-a}
VAR5=${VAR5:-a}

# Determine compatible AAPT2 binary
chmod +x "$MODPATH"/tools/*
if "$MODPATH"/tools/aapt2 version >/dev/null 2>&1; then
    AAPT="$MODPATH/tools/aapt2"
elif "$MODPATH"/tools/aapt264 version >/dev/null 2>&1; then
    AAPT="$MODPATH/tools/aapt264"
else
    echo "Error: No compatible aapt2/aapt264 binary found!"
    exit 1
fi

# Determine compatible zipalign binary by probing actual execution (ARM64 vs ARM32)
can_run_zipalign() {
    local bin="$1"
    [ -x "$bin" ] || return 1
    "$bin" >/dev/null 2>&1
    local rc=$?
    [ "$rc" -eq 0 ] || [ "$rc" -eq 1 ] || [ "$rc" -eq 2 ]
}

ZIPALIGN=""
ARCH_M=$(uname -m 2>/dev/null)
case "$ARCH_M" in
    aarch64|arm64*)
        ZIPALIGN_CANDIDATES="$MODPATH/tools/zipalign $MODPATH/tools/zipalign32"
        ;;
    *)
        ZIPALIGN_CANDIDATES="$MODPATH/tools/zipalign32 $MODPATH/tools/zipalign"
        ;;
esac
for cand in $ZIPALIGN_CANDIDATES; do
    if can_run_zipalign "$cand"; then
        ZIPALIGN="$cand"
        break
    fi
done
if [ -z "$ZIPALIGN" ]; then
    SYS_ZA=$(command -v zipalign 2>/dev/null)
    if [ -n "$SYS_ZA" ] && can_run_zipalign "$SYS_ZA"; then
        ZIPALIGN="$SYS_ZA"
    else
        echo "Error: No compatible zipalign binary found for $ARCH_M!"
        exit 1
    fi
fi

API=$(getprop ro.build.version.sdk)
STAGE="$MODPATH/system/app.staging"

cleanup_tmp() {
    rm -rf "$MODPATH"/compiled*
    rm -rf "$MODPATH"/unsigned*.apk "$MODPATH"/aligned.apk
    rm -rf "$MODPATH"/Mods/Qtmp "$MODPATH"/Mods/HPS1tmp "$MODPATH"/Mods/HPS2tmp
    rm -rf "$STAGE"
}

fail_and_cleanup() {
    echo "Error: $1"
    cleanup_tmp
    exit 1
}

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

# Back gesture backup/restore helpers (preserves original user values)
BACK_BACKUP="/data/adb/HideNavBar_back_backup.sh"

save_back_backup_state() {
    cat <<EOF > "$BACK_BACKUP"
MANAGED_LEFT=$MANAGED_LEFT
MANAGED_RIGHT=$MANAGED_RIGHT
ORIG_LEFT='$ORIG_LEFT'
ORIG_RIGHT='$ORIG_RIGHT'
EOF
}

load_back_backup_state() {
    MANAGED_LEFT=false
    MANAGED_RIGHT=false
    ORIG_LEFT="__UNSET__"
    ORIG_RIGHT="__UNSET__"
    [ -f "$BACK_BACKUP" ] && . "$BACK_BACKUP"
}

disable_back_side() {
    local side="$1"
    local key="back_gesture_inset_scale_${side}"
    local cur
    cur=$(settings get secure "$key" 2>/dev/null | tr -d '\r')
    if [ "$side" = "left" ]; then
        if [ "$MANAGED_LEFT" != true ]; then
            if [ -z "$cur" ] || [ "$cur" = "null" ]; then
                ORIG_LEFT="__UNSET__"
            elif [ "$cur" != "-1" ]; then
                ORIG_LEFT="$cur"
            fi
            MANAGED_LEFT=true
        fi
    else
        if [ "$MANAGED_RIGHT" != true ]; then
            if [ -z "$cur" ] || [ "$cur" = "null" ]; then
                ORIG_RIGHT="__UNSET__"
            elif [ "$cur" != "-1" ]; then
                ORIG_RIGHT="$cur"
            fi
            MANAGED_RIGHT=true
        fi
    fi
    settings put secure "$key" -1 >/dev/null 2>&1
}

restore_back_side() {
    local side="$1"
    local key="back_gesture_inset_scale_${side}"
    local managed orig cur
    if [ "$side" = "left" ]; then
        managed="$MANAGED_LEFT"
        orig="$ORIG_LEFT"
    else
        managed="$MANAGED_RIGHT"
        orig="$ORIG_RIGHT"
    fi
    [ "$managed" = true ] || return 0
    cur=$(settings get secure "$key" 2>/dev/null | tr -d '\r')
    # Only restore if the value is still -1 (do not overwrite manual user changes)
    if [ "$cur" = "-1" ]; then
        if [ "$orig" = "__UNSET__" ] || [ -z "$orig" ]; then
            settings delete secure "$key" >/dev/null 2>&1
        else
            settings put secure "$key" "$orig" >/dev/null 2>&1
        fi
    fi
    if [ "$side" = "left" ]; then
        MANAGED_LEFT=false
        ORIG_LEFT="__UNSET__"
    else
        MANAGED_RIGHT=false
        ORIG_RIGHT="__UNSET__"
    fi
}

# Helper function to compile, zipalign (16KB aligned), and sign an overlay package
compile_and_sign_overlay() {
    # $1 = src_dir, $2 = unsigned_apk, $3 = signed_apk_full_destination, $4 = compile_out

    "$AAPT" compile -v --dir "$MODPATH"/Mods/"$1"/res -o "$MODPATH"/"$4" || return 1

    "$AAPT" link -v --no-resource-deduping -o "$MODPATH"/"$2" \
        -I /system/framework/framework-res.apk \
        --min-sdk-version 29 \
        --target-sdk-version "$API" \
        --manifest "$MODPATH"/Mods/"$1"/AndroidManifest.xml \
        "$MODPATH"/"$4"/* || return 1

    "$ZIPALIGN" -f -p 16 "$MODPATH"/"$2" "$MODPATH"/aligned.apk && \
        mv -f "$MODPATH"/aligned.apk "$MODPATH"/"$2" || return 1

    local JAR
    JAR=$(ls "$MODPATH"/tools/zipsigner*.jar 2>/dev/null | head -n 1)

    if [ "$API" -ge 30 ]; then
        /apex/com.android.art/bin/dalvikvm -Djava.io.tmpdir="$TMPDIR" -Xnoimage-dex2oat -cp "$JAR" com.topjohnwu.utils.ZipSigner "$MODPATH"/"$2" "$3" 2>/dev/null \
        || dalvikvm -Djava.io.tmpdir="$TMPDIR" -Xnoimage-dex2oat -cp "$JAR" com.topjohnwu.utils.ZipSigner "$MODPATH"/"$2" "$3" || return 1
    elif [ "$API" -eq 29 ] && [ "$2" = "unsigned.apk" ]; then
        dalvikvm -Djava.io.tmpdir="$TMPDIR" -Xnoimage-dex2oat -cp "$JAR" com.topjohnwu.utils.ZipSigner "$MODPATH"/"$2" "$3" || return 1
    else
        mv -f "$MODPATH"/"$2" "$3" || return 1
    fi

    [ -s "$3" ] || return 1
    return 0
}

# Prepare clean temporary staging directories (never touch existing system/app yet)
cleanup_tmp
mkdir -p "$STAGE" "$MODPATH"/Mods/Qtmp || fail_and_cleanup "Failed to create staging directories"
cp -rf "$MODPATH"/Mods/QS/* "$MODPATH"/Mods/Qtmp/ || fail_and_cleanup "Failed to copy QS template"

RES="$MODPATH"/Mods/Qtmp/res/values/dimens.xml

if [ "$API" -ge 29 ]; then
    # Apply GCam theme-matching offset at compile time without mutating stored BH/FH
    EFF_BH="$BH"
    EFF_FH="$FH"
    if [ "$GCAM" = true ]; then
        if [ "$EFF_BH" = "0" ] || [ "$EFF_BH" = "0.0" ]; then
            EFF_BH="1.0"
        fi
        if [ "$EFF_FH" = "0" ] || [ "$EFF_FH" = "0.0" ]; then
            EFF_FH="1.0"
        fi
    fi

    # Compute taskbar_stashed_size:
    # On Android 15+ (API 35+), unified Taskbar requires height > 0 (sideHint=BOTTOM)
    # or Quickstep LauncherSwipeHandlerV2 stalls on LAST_TASK when cancelling Recents.
    # Using literal 1px keeps it to 1 physical pixel across all screen densities.
    if [ "$EFF_BH" = "0" ] || [ "$EFF_BH" = "0.0" ]; then
        if [ "$API" -ge 35 ]; then
            TBS="1px"
        else
            TBS="0.0dp"
        fi
    else
        TBS="${EFF_BH}dp"
    fi

    # Larger bottom gesture area (Android 14+): zero only when bottom gestures are disabled
    case "$GS" in
        0|0.0|0.00|0.000) LGH="0.0dp" ;;
        *) LGH="80.0dp" ;;
    esac

    if [ "$API" -lt 32 ]; then
        sed -i '/taskbar_stashed_size/d' "$RES" || fail_and_cleanup "Failed to adjust QS dimens for API < 32"
    fi
    if [ "$API" -lt 34 ]; then
        sed -i '/config_navBarDefaultTransparent/d' "$MODPATH"/Mods/Qtmp/res/values/bools.xml || fail_and_cleanup "Failed to adjust QS bools for API < 34"
        sed -i '/navigation_bar_gesture_larger_height/d' "$RES" || fail_and_cleanup "Failed to adjust QS dimens for API < 34"
    fi

    # Two-pass placeholder replacement to guarantee zero cross-collisions
    sed -i -e "s/0\.3/__BH__/g" -e "s/0\.1/__FH__/g" -e "s/0\.2/__GS__/g" -e "s/0\.4dp/__TBS__/g" -e "s/0\.5dp/__LGH__/g" "$RES" || fail_and_cleanup "Failed to tokenize QS dimens"
    sed -i -e "s/__BH__/$EFF_BH/g" -e "s/__FH__/$EFF_FH/g" -e "s/__GS__/$GS/g" -e "s/__TBS__/$TBS/g" -e "s/__LGH__/$LGH/g" "$RES" || fail_and_cleanup "Failed to substitute QS dimens"

    for config in sw900dp sw600dp 440dpi xhdpi xxhdpi xxxhdpi; do
        mkdir -p "$MODPATH"/Mods/Qtmp/res/values-${config}/ && \
            cp -rf "$RES" "$MODPATH"/Mods/Qtmp/res/values-${config}/ || fail_and_cleanup "Failed to sync QS density $config"
    done

    mkdir -p "$STAGE"/NavigationBarModeGestura/ "$MODPATH"/compiled
    compile_and_sign_overlay "Qtmp" "unsigned.apk" "$STAGE/NavigationBarModeGestura/NavigationBarModeGesturalOverlay.apk" "compiled" || fail_and_cleanup "Failed to compile Qtmp"

    # Legacy Android 10-14 (API < 35) AOSP / Pixel Launcher overlays:
    if [ "$API" -lt 35 ]; then
        if pkg_installed "com.google.android.apps.nexuslauncher"; then
            cp -rf "$MODPATH"/Mods/HPS1 "$MODPATH"/Mods/HPS1tmp || fail_and_cleanup "Failed to copy HPS1 template"
            sed -i -e "s/0\.2/__BH__/g" -e "s/0\.1/__FH__/g" "$MODPATH"/Mods/HPS1tmp/res/values/dimens.xml && \
                sed -i -e "s/__BH__/$EFF_BH/g" -e "s/__FH__/$EFF_FH/g" "$MODPATH"/Mods/HPS1tmp/res/values/dimens.xml || fail_and_cleanup "Failed to update HPS1 dimens"
            mkdir -p "$MODPATH"/Mods/HPS1tmp/res/values-sw600dp-land/ "$STAGE"/P/ "$MODPATH"/compiled2 && \
                cp -rf "$MODPATH"/Mods/HPS1tmp/res/values/dimens.xml "$MODPATH"/Mods/HPS1tmp/res/values-sw600dp-land/ || fail_and_cleanup "Failed to prepare HPS1"
            compile_and_sign_overlay "HPS1tmp" "unsigned2.apk" "$STAGE/P/Pixel.apk" "compiled2" || fail_and_cleanup "Failed to compile HPS1"
        fi
        if pkg_installed "com.android.launcher3"; then
            cp -rf "$MODPATH"/Mods/HPS2 "$MODPATH"/Mods/HPS2tmp || fail_and_cleanup "Failed to copy HPS2 template"
            sed -i -e "s/0\.2/__BH__/g" -e "s/0\.1/__FH__/g" "$MODPATH"/Mods/HPS2tmp/res/values/dimens.xml && \
                sed -i -e "s/__BH__/$EFF_BH/g" -e "s/__FH__/$EFF_FH/g" "$MODPATH"/Mods/HPS2tmp/res/values/dimens.xml || fail_and_cleanup "Failed to update HPS2 dimens"
            mkdir -p "$MODPATH"/Mods/HPS2tmp/res/values-sw600dp-land/ "$STAGE"/L/ "$MODPATH"/compiled3 && \
                cp -rf "$MODPATH"/Mods/HPS2tmp/res/values/dimens.xml "$MODPATH"/Mods/HPS2tmp/res/values-sw600dp-land/ || fail_and_cleanup "Failed to prepare HPS2"
            compile_and_sign_overlay "HPS2tmp" "unsigned3.apk" "$STAGE/L/L3.apk" "compiled3" || fail_and_cleanup "Failed to compile HPS2"
        fi
    else
        echo "API $API: Using framework taskbar_stashed_size=$TBS (skipping HPS1/HPS2 to preserve Taskbar/Recents animations)."
    fi

    if [ "$HKB" = true ]; then
        mkdir -p "$STAGE"/HTK/ "$MODPATH"/compiled9
        compile_and_sign_overlay "HKBT" "unsigned9.apk" "$STAGE/HTK/HTK.apk" "compiled9" || fail_and_cleanup "Failed to compile HKBT"
    fi

    # Copy AOSP / Pixel pill-hiding overlays only when their target launcher/package is installed
    for var in "$VAR3" "$VAR4" "$VAR5"; do
        case "$var" in
            a|Q|QS|Qtmp|"") continue ;;
            PH) pkg_installed "com.google.android.apps.nexuslauncher" || continue ;;
            HL) pkg_installed "com.android.launcher3" || continue ;;
        esac
        if [ -d "$MODPATH"/Mods/"$var" ]; then
            mkdir -p "$STAGE"/"$var" && \
                cp -rf "$MODPATH"/Mods/"$var"/. "$STAGE"/"$var"/ || fail_and_cleanup "Failed to copy $var overlay"
        fi
    done

    if [ "$HKB" = true ] && [ -d "$MODPATH"/Mods/HKB ]; then
        mkdir -p "$STAGE"/HKB && \
            cp -rf "$MODPATH"/Mods/HKB/. "$STAGE"/HKB/ || fail_and_cleanup "Failed to copy HKB overlay"
    fi
fi

# Atomically swap staged overlays into place (keep backup until swap succeeds)
rm -rf "$MODPATH"/system/app.bak
if [ -d "$MODPATH"/system/app ]; then
    mv "$MODPATH"/system/app "$MODPATH"/system/app.bak || fail_and_cleanup "Failed to back up existing system/app"
fi
if ! mv "$STAGE" "$MODPATH"/system/app; then
    [ -d "$MODPATH"/system/app.bak ] && mv "$MODPATH"/system/app.bak "$MODPATH"/system/app
    fail_and_cleanup "Failed to activate staged overlays"
fi
rm -rf "$MODPATH"/system/app.bak

# Clean up temporary build folders
cleanup_tmp

# Apply dynamic (rebootless) back gesture configuration while preserving original user values
load_back_backup_state
if [ "$DBG" = true ]; then
    if [ "$SD" = "l" ]; then
        disable_back_side "left"
        restore_back_side "right"
    else
        disable_back_side "left"
        disable_back_side "right"
    fi
else
    restore_back_side "left"
    restore_back_side "right"
fi
if [ "$MANAGED_LEFT" = true ] || [ "$MANAGED_RIGHT" = true ]; then
    save_back_backup_state
else
    rm -f "$BACK_BACKUP"
fi

echo "Compilation completed successfully!"
exit 0
