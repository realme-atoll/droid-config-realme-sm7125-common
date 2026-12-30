# Per-device adaptation pattern for Realme 8 Pro (RMX3081, SM7125)
# Literal kernel-modules and bluez5 Requires are grepped directly by dhd build_packages.sh.
%package -n patterns-sailfish-device-adaptation-rmx3081
Summary: Jolla HW Adaptation rmx3081
Requires: droid-hal-rmx3081-kernel-modules
Requires: droid-config-rmx3081-bluez5

%include patterns/patterns-sailfish-device-adaptation-sm7125.inc
