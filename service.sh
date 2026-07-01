#!/system/bin/sh

MODDIR=${0%/*}

# Samsung Exynos BT Audio Fix - service.sh
# Applies fixes not available in phh Treble app toggles

log() { echo "[SamBTFix] $1"; }

# === 1. Critical properties (not in phh app toggles) ===

# Re-enable A2DP offload — the old 'Force-disable A2DP offload' toggle
# was removed from newer phh app versions. Without this, Bluetooth stack
# falls back to system_audio_hal path which breaks on Samsung Exynos.
resetprop -n persist.bluetooth.a2dp_offload.disabled false

# Set A2DP offload codec capability string
resetprop persist.vendor.bt.a2dp_offload_cap sbc-aac

# eSCO transport unit size — essential for BT call audio (HFP/SCO)
# Even though available in app, setting it here ensures correct value on boot
resetprop persist.sys.bt.esco_transport_unit_size 16

# === 2. Restart services in correct order ===

restart_service() {
    local svc=$1
    local ctl="ctl.restart"
    local prop=$(getprop init.svc.$svc 2>/dev/null)
    if [ -n "$prop" ]; then
        log "Restarting $svc"
        resetprop $ctl $svc
        sleep 1
    else
        log "Service $svc not found, skipping"
    fi
}

for svc in bluetooth_audio_log seh_audio_interface_service audioserver; do
    restart_service $svc
done

sleep 2
restart_service bluetooth

# === 3. Ensure AOSP Bluetooth audio service is running ===
for svc_path in \
    /system/system_ext/bin/hw/android.hardware.bluetooth.audio-service \
    /system/bin/hw/android.hardware.bluetooth.audio-service; do
    if [ -f "$svc_path" ]; then
        log "Starting $(basename $svc_path)"
        $svc_path &
    fi
done

log "BT audio fix applied"
