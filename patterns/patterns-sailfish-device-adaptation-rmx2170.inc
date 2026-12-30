# Per-device adaptation pattern for Realme 7 Pro (RMX2170, SM7125)
# Literal kernel-modules and bluez5 Requires are grepped directly by dhd build_packages.sh.
%package -n patterns-sailfish-device-adaptation-rmx2170
Summary: Jolla HW Adaptation rmx2170
Requires: droid-hal-rmx2170-kernel-modules
Requires: droid-config-rmx2170-bluez5

%include patterns/patterns-sailfish-device-adaptation-sm7125.inc
