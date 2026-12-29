# Shared Sailfish OS 5.2 HADK adaptation pattern for Realme SM7125

%package -n patterns-sailfish-device-adaptation-%{device}
Summary: Jolla HW Adaptation %{device}
Requires: droid-hal-%{device}
Requires: droid-hal-%{device}-img-boot
Requires: droid-hal-%{device}-kernel-modules
Requires: droid-config-%{device}-sailfish
Requires: droid-config-%{device}-pulseaudio-settings
Requires: droid-config-%{device}-policy-settings
Requires: droid-config-%{device}-preinit-plugin
Requires: droid-config-%{device}-flashing
Requires: droid-config-%{device}-bluez5
Requires: droid-hal-version-%{device}

# Complete Android 11 base (system/vendor/odm/product/system_ext) via droid-system
Requires: droid-system-%{device}

# Hybris packages (built by build_packages.sh --mw)
Requires: libhybris-libEGL
Requires: libhybris-libGLESv2
Requires: libhybris-libwayland-egl

# Bluetooth
Requires: bluebinder

# Telephony
Requires: ofono-binder-plugin
Requires: ofono-binder-plugin-ext-qti
Requires: dummy_netd

# Sensors
Requires: hybris-libsensorfw-qt5-binder

# Fingerprint (side capacitive on RMX2061; optical UDFPS via Sm7125.Udfps on RMX2170/RMX3081)
Requires: sailfish-devicelock-fpd
Requires: sailfish-fpd-community
Requires: droid-biometry-fp
Requires: droid-fake-crypt
Obsoletes: jolla-devicelock-daemon-encpartition

# Vibra
Requires: ngfd-plugin-native-vibrator
Requires: libngf-qt5-qtfeedback

# Display / Wayland / Compositor
Requires: qt5-plugin-generic-evdev
Requires: qt5-qtwayland-wayland_egl
Requires: qt5-qpa-hwcomposer-plugin
Requires: qtscenegraph-adaptation

# Audio
Requires: pulseaudio-modules-droid
Requires: pulseaudio-modules-droid-hidl
Requires: audiosystem-passthrough-dummy-af

# Camera / Media / Flashlight
Requires: droidmedia
Requires: gstreamer1.0-droid
Requires: droidmedia-flashlight

# MCE / USB / RF / Suspend / Location / Splash
Requires: mce-plugin-libhybris
Requires: usb-moded
Requires: rfkill
Requires: geoclue-provider-hybris-binder
Requires: sailfish-connman-plugin-suspend
Requires: yamuisplash

%description -n patterns-sailfish-device-adaptation-%{device}
Pattern with packages for %{device} HW Adaptation

%files -n patterns-sailfish-device-adaptation-%{device}
