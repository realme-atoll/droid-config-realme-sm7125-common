# Official Sailfish OS HADK droid-config spec for Realme 8 Pro (RMX3081, SM7125)
%define device rmx3081
%define vendor realme

%define vendor_pretty Realme
%define device_pretty 8 Pro

%define android_version_major 11
%define community_adaptation 1
%define pixel_ratio 1.75
%define have_modem 1

%define ofono_enable_plugins bluez5,hfp_ag_bluez5
%define ofono_disable_plugins bluez4,dun_gw_bluez4,hfp_ag_bluez4,hfp_bluez4,dun_gw_bluez5,hfp_bluez5

Provides: ofono-configs
Obsoletes: ofono-configs-mer
Obsoletes: ofono-configs-binder

%include droid-configs-device/droid-configs.inc
%include patterns/patterns-sailfish-device-adaptation-rmx3081.inc
%include patterns/patterns-sailfish-device-configuration-rmx3081.inc

%triggerin -n droid-config-%{device}-sailfish -- lipstick-jolla-home-qt5 lipstick-jolla-home-qt5-components jolla-camera jolla-settings-system
[ -x /usr/bin/droid/sm7125-patch-statusarea.py ] && /usr/bin/python3 /usr/bin/droid/sm7125-patch-statusarea.py || :
[ -x /usr/bin/droid/sm7125-patch-notifications.py ] && /usr/bin/python3 /usr/bin/droid/sm7125-patch-notifications.py || :
[ -x /usr/bin/droid/sm7125-patch-udfps.py ] && /usr/bin/python3 /usr/bin/droid/sm7125-patch-udfps.py || :
