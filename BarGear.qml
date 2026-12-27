import QtQuick
import qs.sdk

BarFace {
    id: root
    onClicked: root.togglePopup("panel")
    PluginIcon {
        text: "󰒓"
        font.pixelSize: root.s(15)
    }
}
