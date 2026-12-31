# Shared Sailfish OS 5.2 HADK droid-config settings for Realme SM7125
%define vendor realme
%define vendor_pretty Realme

%define android_version_major 11
%define pixel_ratio 1.75
%define have_modem 1
%define extra_do_not_move_to_lib64 "sm7125"

%define ofono_enable_plugins bluez5,hfp_ag_bluez5
%define ofono_disable_plugins bluez4,dun_gw_bluez4,hfp_ag_bluez4,hfp_bluez4,dun_gw_bluez5,hfp_bluez5

Provides: ofono-configs
Obsoletes: ofono-configs-mer
Obsoletes: ofono-configs-binder

%include droid-configs-device/droid-configs.inc
%include patterns/patterns-sailfish-device-adaptation-%{device}.inc
%include patterns/patterns-sailfish-device-configuration-sm7125.inc

%triggerin -n droid-config-%{device}-sailfish -- lipstick-jolla-home-qt5 lipstick-jolla-home-qt5-components jolla-camera jolla-settings-system jolla-settings-networking mtp-vendor-configuration-sailfish
for name in statusarea notifications pininput camera storage datacounters %{?have_udfps:udfps} cutout; do
    patcher="/usr/bin/droid/sm7125-patch-$name.py"
    [ -x "$patcher" ] && /usr/bin/python3 "$patcher" || :
done
