# Per-device adaptation pattern for Realme 7 Pro (RMX2170, SM7125)
# dhd checks the per-device file directly for these dependencies.
%package -n patterns-sailfish-device-adaptation-rmx2170
Summary: Jolla HW Adaptation rmx2170
Requires: droid-hal-rmx2170-kernel-modules
Requires: droid-config-rmx2170-bluez5
Requires: dbus
Requires: gstreamer1.0-droid
Requires: pulseaudio-modules-droid-hidl

%include patterns/patterns-sailfish-device-adaptation-sm7125.inc
