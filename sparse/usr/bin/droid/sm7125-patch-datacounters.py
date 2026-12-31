#!/usr/bin/env python3
"""Read rmnet_data* sysfs counters when connman leaves cellular stats empty (IPv6-only/CLAT)."""

import sys

sys.path.insert(0, "/usr/lib/sm7125")
from qmlpatch import patch_file

LABEL = "sm7125-patch-datacounters"
DATACOUNTERS_PATH = "/usr/share/jolla-settings/pages/datacounters/mainpage.qml"
MARKER = "sm7125 rmnet fallback"

REPLACEMENTS = [
    (
        '                if (resetType === "cellular") {\n'
        "                    for (var i = 0; i < resetCellularServices.length; ++i) {\n"
        "                        usageCounter.resetServiceCounter(resetCellularServices[i])\n"
        "                    }\n"
        '                } else if (resetType === "wifi") {\n',
        '                if (resetType === "cellular") {\n'
        "                    for (var i = 0; i < resetCellularServices.length; ++i) {\n"
        "                        usageCounter.resetServiceCounter(resetCellularServices[i])\n"
        "                    }\n"
        "                    _sm7125RmnetRxBase.value = _sm7125RmnetRxRaw\n"
        "                    _sm7125RmnetTxBase.value = _sm7125RmnetTxRaw\n"
        "                    _sm7125RefreshRmnet()\n"
        '                } else if (resetType === "wifi") {\n',
    ),
    (
        '                            homeSent: resetType !== "cellular" && usageCounter.cellularHomeSent[subscriberIdentity]\n'
        "                                      ? usageCounter.cellularHomeSent[subscriberIdentity]\n"
        "                                      : 0\n",
        '                            homeSent: resetType !== "cellular"\n'
        "                                      ? (usageCounter.cellularHomeSent[subscriberIdentity] > 0\n"
        "                                         ? usageCounter.cellularHomeSent[subscriberIdentity]\n"
        "                                         : mainPage._sm7125RmnetTx)\n"
        "                                      : 0\n",
    ),
    (
        '                            homeReceived: resetType !== "cellular" && usageCounter.cellularHomeReceived[subscriberIdentity]\n'
        "                                          ? usageCounter.cellularHomeReceived[subscriberIdentity]\n"
        "                                          : 0\n",
        '                            homeReceived: resetType !== "cellular"\n'
        "                                          ? (usageCounter.cellularHomeReceived[subscriberIdentity] > 0\n"
        "                                             ? usageCounter.cellularHomeReceived[subscriberIdentity]\n"
        "                                             : mainPage._sm7125RmnetRx)\n"
        "                                          : 0\n",
    ),
    (
        "    BusyLabel {\n",
        f"    // {MARKER}: SFOS 5.2 connman leaves cellular stats.home empty\n"
        "    // on IPv6-only networks (e.g. Jio 4G with CLAT). Read rmnet_data* directly.\n"
        "    property double _sm7125RmnetRxRaw: 0\n"
        "    property double _sm7125RmnetTxRaw: 0\n"
        "    property double _sm7125RmnetRx: _sm7125RmnetRxRaw >= _sm7125RmnetRxBase.value\n"
        "                                      ? (_sm7125RmnetRxRaw - _sm7125RmnetRxBase.value)\n"
        "                                      : _sm7125RmnetRxRaw\n"
        "    property double _sm7125RmnetTx: _sm7125RmnetTxRaw >= _sm7125RmnetTxBase.value\n"
        "                                      ? (_sm7125RmnetTxRaw - _sm7125RmnetTxBase.value)\n"
        "                                      : _sm7125RmnetTxRaw\n"
        "\n"
        "    ConfigurationValue {\n"
        "        id: _sm7125RmnetRxBase\n"
        '        key: "/apps/jolla-settings/sm7125_rmnet_rx_base"\n'
        "        defaultValue: 0\n"
        "    }\n"
        "\n"
        "    ConfigurationValue {\n"
        "        id: _sm7125RmnetTxBase\n"
        '        key: "/apps/jolla-settings/sm7125_rmnet_tx_base"\n'
        "        defaultValue: 0\n"
        "    }\n"
        "\n"
        "    function _sm7125ReadSysfsNum(p) {\n"
        "        try {\n"
        "            var xhr = new XMLHttpRequest()\n"
        '            xhr.open("GET", "file://" + p, false)\n'
        "            xhr.send()\n"
        '            var v = parseFloat((xhr.responseText || "").trim())\n'
        "            return isNaN(v) ? 0 : v\n"
        "        } catch (e) {\n"
        "            return 0\n"
        "        }\n"
        "    }\n"
        "\n"
        "    function _sm7125RefreshRmnet() {\n"
        "        var rx = 0\n"
        "        var tx = 0\n"
        "        for (var i = 0; i <= 10; ++i) {\n"
        '            rx += _sm7125ReadSysfsNum("/sys/class/net/rmnet_data" + i + "/statistics/rx_bytes")\n'
        '            tx += _sm7125ReadSysfsNum("/sys/class/net/rmnet_data" + i + "/statistics/tx_bytes")\n'
        "        }\n"
        "        _sm7125RmnetRxRaw = rx\n"
        "        _sm7125RmnetTxRaw = tx\n"
        "    }\n"
        "\n"
        "    Timer {\n"
        "        interval: 2000\n"
        "        repeat: true\n"
        "        running: Qt.application.active && mainPage.status === PageStatus.Active\n"
        "        triggeredOnStart: true\n"
        "        onTriggered: mainPage._sm7125RefreshRmnet()\n"
        "    }\n"
        "\n"
        "    BusyLabel {\n",
    ),
]


def main() -> int:
    path = sys.argv[1] if len(sys.argv) > 1 else DATACOUNTERS_PATH
    patch_file(path, LABEL, MARKER, REPLACEMENTS)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
