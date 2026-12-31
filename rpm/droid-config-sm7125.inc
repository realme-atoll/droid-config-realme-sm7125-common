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
[ -x /usr/bin/droid/sm7125-patch-statusarea.py ] && /usr/bin/python3 /usr/bin/droid/sm7125-patch-statusarea.py || :
[ -x /usr/bin/droid/sm7125-patch-notifications.py ] && /usr/bin/python3 /usr/bin/droid/sm7125-patch-notifications.py || :
[ -x /usr/bin/droid/sm7125-patch-pininput.py ] && /usr/bin/python3 /usr/bin/droid/sm7125-patch-pininput.py || :
[ -x /usr/bin/droid/sm7125-patch-camera.py ] && /usr/bin/python3 /usr/bin/droid/sm7125-patch-camera.py || :
[ -x /usr/bin/droid/sm7125-patch-storage.py ] && /usr/bin/python3 /usr/bin/droid/sm7125-patch-storage.py || :
[ -x /usr/bin/droid/sm7125-patch-datacounters.py ] && /usr/bin/python3 /usr/bin/droid/sm7125-patch-datacounters.py || :
%if 0%{?have_udfps}
[ -x /usr/bin/droid/sm7125-patch-udfps.py ] && /usr/bin/python3 /usr/bin/droid/sm7125-patch-udfps.py || :
%endif
[ -x /usr/bin/droid/sm7125-patch-cutout.py ] && /usr/bin/python3 /usr/bin/droid/sm7125-patch-cutout.py || :
