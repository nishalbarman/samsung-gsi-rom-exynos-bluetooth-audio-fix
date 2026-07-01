# SamExynosBTAudioFix

A Magisk module that fixes **Bluetooth A2DP (media) + SCO (call) audio** on Samsung Exynos devices (SM-E146B) running Android 13+ GSIs.

## Features

- **A2DP media audio** — music, videos, games over Bluetooth earbuds/speakers
- **SCO call audio** — hands-free calling over Bluetooth headset (requires phh app Samsung features)
- Preserves all Samsung vendor audio configurations — only adds what's missing
- No overlap with phh Treble app toggles — only structural fixes the app can't provide

## Requirements

- Samsung Exynos device (SM-E146B or similar)
- Android 13+ GSI (phh-Treble based)
- Magisk installed
- phh Treble app with **Samsung features** enabled (for `g_call_state` call audio routing)

## Installation

1. Flash `SM-E146B_BT_Fix.zip` in Magisk Manager
2. Reboot
3. In phh Treble Settings → Samsung features — enable any toggle so the call-state TelephonyCallback registers

## What this module fixes vs what the app handles

| Layer | Module | phh Treble app |
|-------|--------|----------------|
| VINTF manifest | Registers `IBluetoothAudioProviderFactory` (AOSP HAL) | — |
| Audio policy | Patches vendor config at install to add `bluetooth` module | — |
| SELinux | Rules for BT audio HAL binder/IPC | — |
| A2DP offload | `persist.bluetooth.a2dp_offload.disabled=false` (removed from newer app) | — |
| Offload codecs | `persist.vendor.bt.a2dp_offload_cap=sbc-aac` | — |
| HCI feature queries | Clears `*.features/*states` (cause crashes on GSI) | — |
| eSCO transport | Sets `persist.sys.bt.esco_transport_unit_size=16` | Same toggle available |
| Call state → Samsung HAL | — | `AudioSystem.setParameters("g_call_state=...")` |
| Alternate audio policy | — | `persist.sys.phh.caf.audio_policy=1` |
| Disable audio effects | — | `persist.sys.phh.disable_audio_effects=1` |
| System-wide BT HAL | — | `persist.bluetooth.system_audio_hal.enabled` |

## How it works

### The problem

Samsung Exynos devices have a proprietary Bluetooth audio HAL (`ISehBluetoothAudioProviderFactory`). The AOSP Bluetooth stack in a GSI doesn't know about this interface — it queries the standard `IBluetoothAudioProviderFactory` instead. With no matching service registered, the A2DP session is never established.

Even with `persist.bluetooth.system_audio_hal.enabled=true` (the phh workaround), audio flows through Samsung's `primary` audio HAL which still expects session info from `ISehBluetoothAudioProviderFactory` — so PCM is routed to the A2DP device port but silently dropped.

### The fix

1. **VINTF manifest** (`aosp_bt_audio.xml`): Registers `android.hardware.bluetooth.audio.IBluetoothAudioProviderFactory` — the standard AOSP HAL the Bluetooth stack looks for.

2. **Audio policy** (`customize.sh` → patched `audio_policy_configuration.xml`): At install time, copies your device's actual Samsung config and adds the AOSP `bluetooth` module via `xi:include`. This tells AudioFlinger it can route A2DP audio to `audio.bluetooth.default.so` (standard AOSP encoder) instead of Samsung's `primary` HAL.

3. **A2DP offload re-enabled** (`service.sh`): Forces `persist.bluetooth.a2dp_offload.disabled=false` — the old "Force-disable A2DP offload" toggle that was removed from newer phh app versions. Without this, the stack falls back to the broken `system_audio_hal` path.

4. **HCI workarounds** (`system.prop`): Clears Samsung-specific HCI feature queries that the GSI's Bluetooth stack can't handle, preventing negotiation failures.

### Audio flow after fix

```
App (Spotify/YouTube)
  → AudioFlinger
    → bluetooth module (audio.bluetooth.default.so)
      → SBC/AAC encoding
        → Bluetooth stack (via IBluetoothAudioProvider callback)
          → BT controller → earbuds
```

This completely bypasses Samsung's proprietary `ISehBluetoothAudioProviderFactory` and `primary` HAL for A2DP.

## Files

| File | Purpose |
|------|---------|
| `customize.sh` | Patches vendor audio policy at install time |
| `system.prop` | Clears unsupported HCI feature queries |
| `service.sh` | Re-enables A2DP offload, sets eSCO, restarts services |
| `sepolicy.rule` | SELinux permissions for BT audio HAL binder communication |
| `system/vendor/etc/vintf/manifest/aosp_bt_audio.xml` | Registers AOSP `IBluetoothAudioProviderFactory` |
| `system/vendor/etc/bluetooth_audio_policy_configuration.xml` | Standard AOSP bluetooth audio module config |

## Troubleshooting

- **No media audio**: Ensure "Use System Wide BT HAL" is OFF in phh app (Misc → Bluetooth). The module needs the A2DP offload path, not the software fallback.
- **No call audio**: Enable Samsung features in phh app so `g_call_state` is set during calls. Also set eSCO transport unit size to 16 in Misc → Bluetooth.
- **Check SELinux denials**: `adb logcat -b events | grep avc`
- **Check A2DP session**: `adb logcat -b main | grep -iE "a2dp|bluetooth.*audio|provider"` — look for "IBluetoothAudioProviderFactory" or "A2DP offload" messages.
