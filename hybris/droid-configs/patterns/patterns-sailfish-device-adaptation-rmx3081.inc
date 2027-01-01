# Per-device adaptation pattern for Realme 8 Pro (RMX3081, SM7125)
# dhd checks the per-device file directly for these dependencies.
%package -n patterns-sailfish-device-adaptation-rmx3081
Summary: Jolla HW Adaptation rmx3081
Requires: droid-hal-rmx3081-kernel-modules
Requires: droid-config-rmx3081-bluez5
Requires: dbus
Requires: gstreamer1.0-droid
Requires: pulseaudio-modules-droid-hidl

%include patterns/patterns-sailfish-device-adaptation-sm7125.inc
