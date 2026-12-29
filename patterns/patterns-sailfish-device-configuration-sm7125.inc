# Shared Sailfish OS 5.2 HADK configuration pattern for Realme SM7125

%package -n patterns-sailfish-device-configuration-%{device}
Summary: Jolla Configuration %{device}
Requires: patterns-sailfish-device-configuration-common-%{device}
Requires: patterns-sailfish-device-adaptation-%{device}

Requires: patterns-sailfish-cellular-apps
Requires: patterns-sailfish-device-tools
Requires: sailfish-content-graphics-z%{icon_res}
Requires: jolla-settings-networking-multisim
Requires: jolla-settings-system-flashlight
Requires: patterns-sailfish-consumer-generic
Requires: geoclue-provider-mlsdb
Requires: mapplauncherd-booster-silica-qt5-media

%description -n patterns-sailfish-device-configuration-%{device}
Pattern with packages for %{device} configurations

%files -n patterns-sailfish-device-configuration-%{device}
