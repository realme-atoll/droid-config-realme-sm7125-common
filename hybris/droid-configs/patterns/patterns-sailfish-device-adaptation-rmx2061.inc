# Per-device adaptation pattern for Realme 6 Pro (RMX2061, SM7125)
# dhd checks the per-device file directly for these dependencies.
%package -n patterns-sailfish-device-adaptation-rmx2061
Summary: Jolla HW Adaptation rmx2061
Requires: droid-hal-rmx2061-kernel-modules
Requires: droid-config-rmx2061-bluez5
Requires: gstreamer1.0-droid
Requires: pulseaudio-modules-droid-hidl

%include patterns/patterns-sailfish-device-adaptation-sm7125.inc
