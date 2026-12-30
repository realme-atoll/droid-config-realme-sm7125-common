# Per-device adaptation pattern for Realme 6 Pro (RMX2061, SM7125)
# Literal kernel-modules and bluez5 Requires are grepped directly by dhd build_packages.sh.
%package -n patterns-sailfish-device-adaptation-rmx2061
Summary: Jolla HW Adaptation rmx2061
Requires: droid-hal-rmx2061-kernel-modules
Requires: droid-config-rmx2061-bluez5

%include patterns/patterns-sailfish-device-adaptation-sm7125.inc
