##########################################################################################
#
# NavTweaks / HideNavBar - Custom Installation Logic
#
##########################################################################################

# ----------------------------------------------------------------------------------------
# 0. INITIALIZE LANGUAGE & CHECK FOR METAMODULES
# ----------------------------------------------------------------------------------------
LANG=$(settings get system system_locales)
LANGS=$(echo "${LANG:0:2}")

# Verify locale files exist, otherwise default to English
if [ -f "$MODPATH"/Lang/"$LANGS"/"$LANGS"10.txt ]; then
    :
else
    LANGS=en
fi

LNG="$MODPATH"/Lang/"$LANGS"/"$LANGS"

# Metamodule check applies to KernelSU/APatch only (never Magisk)
if $KSU; then
    METAMODULE_FOUND=false
    METAMODULE_DISABLED=false
    for PROP in /data/adb/modules/*/module.prop; do
        [ -f "$PROP" ] || continue
        if grep -qE "^metamodule=(1|true)" "$PROP"; then
            MODDIR=$(dirname "$PROP")
            if [ -f "$MODDIR/disable" ]; then
                METAMODULE_DISABLED=true
            else
                METAMODULE_FOUND=true
                break
            fi
        fi
    done
    if ! $METAMODULE_FOUND; then
        if $METAMODULE_DISABLED; then
            cat "$LNG"14.txt
        else
            cat "$LNG"13.txt
        fi
        sleep 10
        am start -a android.intent.action.VIEW -d "https://github.com/Hybrid-Mount/meta-hybrid_mount/releases" >/dev/null 2>&1
        abort "! No active metamodule found. Aborting!"
    fi
fi

# ----------------------------------------------------------------------------------------
# 1. LOAD CONFIGURATION OR COMMENCE INTERACTIVE VOLUME KEY SETUP
# ----------------------------------------------------------------------------------------
GS=18.0
BH=0.0
FH=0.0
HKB=false
DBG=false
SD=b
HD=false
VAR3=a
VAR4=a
VAR5=a
GCAM=false
SS=false
HIDE=false

USE_SAVED_CONFIG=false
if [ -f /data/adb/HideNavBar_config.sh ]; then
    ui_print "     Loading saved configuration..."
    . /data/adb/HideNavBar_config.sh
    USE_SAVED_CONFIG=true
else
    # First time installation: fall back to volume key prompts

    # Step A: Hide navigation bar
    cat "$LNG"10.txt
    if $VKSEL; then
         BH=0.0
         SS=true
         HIDE=true
         VAR3=a
    else
         FH=48.0
         BH=18.0
         SS=true
    fi

    # Step B: Hide keyboard space
    if [ "$HIDE" = true ] ; then
         cat "$LNG"11.txt
         if $VKSEL; then
              FH=0.0
              SS=true
              HKB=true
              VAR5=HL
              VAR4=PH
              VAR3=a
         else
              FH=48.0
              SS=true
         fi
    fi

    # Step C: Hide gesture pill
    if [ "$HIDE" = true ] ; then
         if [ "$FH" = 48.0 ] ; then
              cat "$LNG"2.txt
              if $VKSEL; then
              VAR3=HP
              VAR4=PH
              VAR5=HL
              HD=true
              else
              VAR3=a
              VAR4=a
              VAR5=a
              fi
         fi
    fi

    # Step D: Hide keyboard buttons
    if [ "$API" -ge 29 ]; then
     if [ "$FH" = 48.0 ] ; then
      cat "$LNG"8.txt
      if $VKSEL; then
      HKB=true
      else
      HKB=false
      fi
     fi
    fi

    # Step E: Reduce space under keyboard
    if [ "$FH" = 48.0 ] ; then
         cat "$LNG"3.txt
         if $VKSEL; then
         FH=16.0
         fi
    fi

    # Step F: Disable bottom gestures
    if [ "$HIDE" = true ] ; then
         cat "$LNG"12.txt
         if $VKSEL; then
         GS=0.0
         SS=false
         else
         GS=32.0
         fi
    fi

    # Step G: Gesture sensitivity
    if [ "$SS" = true ] ; then
         cat "$LNG"4.txt
         if $VKSEL; then
         GS=18.0
         else
         GS=32.0
         fi
    fi

    # Step H: Workaround theme pill (GCam Fix)
    # Applied at compile time in compile_overlays.sh without overwriting BH/FH
    if [ "$SS" = true ] ; then
         cat "$LNG"9.txt
         if $VKSEL; then
          GCAM=true
         else
          GCAM=false
         fi
    fi

    # Step I: Disable back gesture (Android 10 Q)
    if [ "$API" -eq 29 ] && [ "$FH" = 0.0 ] ; then
         cat "$LNG"5.txt
         if $VKSEL; then
         cp -rf "$MODPATH"/Mods/DBGQ/* "$MODPATH"
         fi
    fi

    # Step J: Disable back gesture (Android 11+ R+)
    # Actual secure settings are backed up and applied by compile_overlays.sh
    if [ "$API" -ge 30 ] ; then
         cat "$LNG"5.txt
         if $VKSEL; then
         DBG=true
         else
         DBG=false
         fi
    fi

    # Step K: Disable back side selector
    if [ "$DBG" = true ] ; then
         cat "$LNG"6.txt
         if $VKSEL; then
         SD=l
         else
         SD=b
         fi
    fi

    if [ "$DBG" = true ] ; then
        cat "$LNG"7.txt
    fi

    # Stage parameters to temporary config; promote only after compilation succeeds
    cat <<EOF > /data/adb/HideNavBar_config.sh.tmp
GS=$GS
BH=$BH
FH=$FH
HKB=$HKB
DBG=$DBG
SD=$SD
HD=$HD
VAR3=$VAR3
VAR4=$VAR4
VAR5=$VAR5
GCAM=$GCAM
EOF
fi

# ----------------------------------------------------------------------------------------
# 2. COMPILE OVERLAYS AND RUN DEPLOYMENT
# ----------------------------------------------------------------------------------------
ui_print "     Compiling overlays..."
if [ "$USE_SAVED_CONFIG" = true ]; then
    sh "$MODPATH"/compile_overlays.sh /data/adb/HideNavBar_config.sh || abort "! Overlay compilation failed!"
else
    if ! sh "$MODPATH"/compile_overlays.sh /data/adb/HideNavBar_config.sh.tmp; then
        rm -f /data/adb/HideNavBar_config.sh.tmp
        abort "! Overlay compilation failed!"
    fi
    mv -f /data/adb/HideNavBar_config.sh.tmp /data/adb/HideNavBar_config.sh || abort "! Failed to save configuration!"
fi

# Deploy boot-service runner script to module root
cp -rf "$MODPATH"/tools/service.sh "$MODPATH" || abort "! Failed to deploy service.sh!"

# ----------------------------------------------------------------------------------------
# 3. KERNELSU SYSTEMUI PERMISSIONS WARNING
# ----------------------------------------------------------------------------------------
if [ -d "/data/adb/ksud" ]; then
    ui_print ""
    ui_print "     For KernelSU make sure to give disable unmount for SystemUI and the system launcher"
fi

ui_print "     Complete"
