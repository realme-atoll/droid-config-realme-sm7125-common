# Official Sailfish OS 5.2 HADK adaptation pattern for Realme 7 Pro (RMX2170, SM7125)

%package -n patterns-sailfish-device-adaptation-rmx2170
Summary: Jolla HW Adaptation rmx2170
Requires: droid-hal-rmx2170
Requires: droid-hal-rmx2170-img-boot
Requires: droid-hal-rmx2170-kernel-modules
Requires: droid-config-rmx2170-sailfish
Requires: droid-config-rmx2170-pulseaudio-settings
Requires: droid-config-rmx2170-policy-settings
Requires: droid-config-rmx2170-preinit-plugin
Requires: droid-config-rmx2170-flashing
Requires: droid-config-rmx2170-bluez5
Requires: droid-hal-version-rmx2170

# Complete Android 11 base (system/vendor/odm/product/system_ext) via droid-system
Requires: droid-system-rmx2170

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

# Fingerprint (optical UDFPS on RMX2170; wrapper HAL manages HBM/fppress)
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

%description -n patterns-sailfish-device-adaptation-rmx2170
Pattern with packages for rmx2170 HW Adaptation

%files -n patterns-sailfish-device-adaptation-rmx2170
