# NavTweaks (former Fullscreen/Immersive gestures) 10-15

![](https://i.imgur.com/vcXAreJ.png)

This Magisk Module lets you tweak the appearence of Android 10-15's navigation bar.

## Requirements
- Android 10-17
- Magisk 20+ or KernelSU (likely Apatch as well)

## Fork Notes
Modified with Gemini 4 for AOSP / Custom ROMs on Android 10-17 (tested on Mi 9T running PixelOS 17.2):
- Sets framework `taskbar_stashed_size` to `1px` when hiding the navbar (`BH=0`) on Android 15+ (API 35+), keeping `navigationBars` at 1 physical pixel with `sideHint=BOTTOM` so Quickstep `LauncherSwipeHandlerV2` never stalls on `LAST_TASK` when cancelling Recents, while eliminating the `24dp` bottom gap.
- Sets `config_navBarDefaultTransparent=true` on Android 14+ (API 34+) and enables `com.android.internal.systemui.navbar.transparent` when present.
- Adds `input_method_navigation_bar_height` (keyboard space on large screens) and `navigation_bar_gesture_larger_height` (`0dp` only when bottom gestures are disabled, otherwise `80dp`) in `Mods/QS`.
- Skips legacy `HPS1` (`dan.overlayd`) and `HPS2` (`dan.aosp`) launcher size overlays on API 35+ (preserving Taskbar/Recents animations on both Pixel Launcher and AOSP Launcher3 ROMs).
- Hardens `compile_overlays.sh`: builds overlays atomically in a staging directory before swapping `system/app`, matches overlay `targetSdkVersion` to device API (removing hardcoded `targetSdkVersion="29"` from manifests), probes `zipalign` execution for ARM64/ARM32 compatibility, applies GCam `0 -> 1.0` offset at compile time without mutating saved `BH`/`FH`, uses two-pass placeholder replacement to prevent `sed` cross-collisions, removes `-Xnodex2oat` for modern ART `ZipSigner`, adds `PM_READY` recovery fallback, avoids mutating `Mods/HPS*` templates in-place, and skips unused OEM overlays.
- Adds `uninstall.sh` and original-value backup/restore for `back_gesture_inset_scale_left`/`right` so user back-gesture sensitivity is restored when disabling the option or uninstalling the module.
- Hardens `tools/service.sh`: resolves `resetprop` path across Magisk/KernelSU, builds the expected overlay list from installed APKs, waits up to 60s for `OverlayManagerService` to register all expected overlays before exiting, and sets overlay priority to `highest`.
- Hardens `common/install.sh` & `common/functions.sh`: aborts installation if overlay compilation or `service.sh` deployment fails, preserves script `#!/...` shebangs when stripping comments, reuses saved config across Magisk/KernelSU/APatch, initializes defaults, uses POSIX redirections, and skips metamodule check on Magisk.
- Fixes WebUI bugs in `webroot/js/main.js`: stages config and checks `exec()` `errno` before showing success or rebooting, keeps `BH`/`FH` intact when toggling `GCAM`, keeps Hide Keyboard Buttons and Hide Pill visible when `FH=0`, stops `FH=0` from mutating `HKB`/`HD`/`VAR3-5`, backs up/restores back-gesture settings, guards Apply & Reboot against double-clicks, and adds 10-language `applied_instantly` translations.
- Adds `.gitattributes` enforcing LF line endings for `.sh`, `.prop`, `update-binary`, and `updater-script`, and removes upstream `updateJson` from `module.prop`.

### Credits (Fork)
- [DanGLVK/Hide-Navbar](https://github.com/DanGLVK/Hide-Navbar) for the original NavTweaks / Hide-Navbar module and Android 17 framework dimension ideas (`input_method_navigation_bar_height`, `navigation_bar_gesture_larger_height`) from v31.0.
- [FatVenom/Hide-Navbar-A17](https://github.com/FatVenom/Hide-Navbar-A17) for Android 17 build/boot/WebUI reliability improvements (`--target-sdk-version`, two-pass `sed` placeholders, ART `ZipSigner` fix, `PM_READY` fallback, `OverlayManagerService` readiness wait, `set-priority highest`, `resetprop` lookup, `.gitattributes`, and WebUI translations/double-click guard).
- Modified and verified with Gemini 4.

## Installation 
1. Flash the module
2. Select the desired options on the volume selector
3. Reboot
4. Enjoy!

## Disclaimer
- GSI compabitility isn't guaranteed due to Magisk's inconsistent GSI support
- Navbar coloring (getting light/dark) doesn't work on Android 11+ (using the Coloring fix/workaround option may fix it but it's not guaranteed)
- KernelSU users need to add the SystemUI app to the root list (no need to grant root access, just make sure unmount modules is disabled to it)

## Links
- [GitHub](https://github.com/Magisk-Modules-Repo/HideNavBar) 
- [Telegram Channel](https://t.me/danmgk)
- [PayPal](https://www.paypal.com/donate/?hosted_button_id=BJAJW4755BXFY)
- Revolut Tag @danielem47
- Litecoin/LTC (ltc1qlens88rlj8vpjt9r4kt2mqrma6nq3v3aylgef6)
- Etherium/ETH (0x2c8d02EA7202eaf9DAC14af6ABc178Cb34Cd3f00)

### Translation
 If you wish to have the installer translated to your language send me a text file containing all lines (inside ui_print in common/install.sh) either on Github or my Email

Be sure to omit special symbols such as á,ã as Magisk/KSU's terminal window won't render them properly 

## Special Thanks
- [skittles9823](https://github.com/skittles9823) for his help with the initial install script 

- [Nebulart](https://t.me/nebulart) for the banner

- [Samchugit](https://github.com/samchugit) for making the original immersive gestures module

- [Zackptg5](https://github.com/Zackptg5) for the MMT-Ex template

- [Topjohnwu](https://github.com/topjohnwu) for making Magisk

- [RKBDI](https://t.me/RKBDI) for the Rboard module

- [Gnonymous7](https://github.com/Gnonymous7) for some general inspiration

- [AAGaming00](https://github.com/AAGaming00/aapt2) for his AAPT2 binary

- All Custom ROMs who made my module an official feature in their ROM (AOSIP, Havoc & etc)
