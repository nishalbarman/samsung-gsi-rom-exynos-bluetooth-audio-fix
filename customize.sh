#!/sbin/sh

# Samsung Exynos BT Audio Fix - customize.sh
# Runs during Magisk module installation
# Patches vendor's audio_policy_configuration.xml to add bluetooth module include

VENDOR_APC="/vendor/etc/audio_policy_configuration.xml"
MODULE_APC="${MODPATH}/system/vendor/etc/audio_policy_configuration.xml"
BT_INCLUDE="bluetooth_audio_policy_configuration.xml"

if [ -f "$VENDOR_APC" ]; then
    ui_print "- Patching vendor audio_policy_configuration.xml..."

    cp -f "$VENDOR_APC" "$MODULE_APC"

    if grep -q "bluetooth_audio_policy_configuration" "$MODULE_APC"; then
        ui_print "- Bluetooth module already included"
    else
        # Add xi namespace if missing
        if ! grep -q "xmlns:xi=" "$MODULE_APC"; then
            ui_print "- Adding xi:include namespace"
            sed -i 's|<audioPolicyConfiguration |<audioPolicyConfiguration xmlns:xi="http://www.w3.org/2001/XInclude" |' "$MODULE_APC"
        fi
        # Insert bluetooth module include before </modules>
        sed -i '/<\/modules>/i\    <xi:include href="'"$BT_INCLUDE"'"/>' "$MODULE_APC"
        ui_print "- Added bluetooth audio policy module"
    fi
else
    ui_print "- Vendor audio_policy_configuration.xml not found"
    ui_print "- No audio policy changes will be made"
fi
