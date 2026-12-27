import QtQuick
import qs.sdk

// One setting row: header, switch, slider, select, color or text field
Item {
    id: row

    property var plugin: null
    property var spec: null
    property var value: undefined
    property bool changed: false
    property bool pending: false
    property bool animateIn: true
    property int order: 0
    signal edited(var value)
    signal cleared()

    function s(v) { return plugin ? plugin.s(v) : v; }
    function tr(k) { return plugin ? plugin.t(k, k) : k; }
    readonly property var theme: plugin ? plugin.theme : null
    readonly property bool isHeader: spec && spec.type === "header"
    readonly property bool known: value !== undefined && value !== null
    readonly property color accent: theme ? theme.mauve : "transparent"
    readonly property color pendingColor: theme ? theme.peach : "transparent"
    readonly property bool showDot: !isHeader && (changed || pending)

    readonly property bool multiLineSelect: {
        if (!spec || spec.type !== "select" || !spec.options) return false;
        if (spec.options.length > 3) return true;
        let chars = 0;
        for (let i = 0; i < spec.options.length; i++) {
            const o = spec.options[i];
            const lbl = (typeof o === "object" && o !== null) ? tr(o.label) : tr("opt_" + String(o));
            chars += lbl.length;
        }
        return chars > 22;
    }

    implicitHeight: {
        if (!spec) return s(48);
        if (spec.type === "header") return s(30);
        if (spec.type === "slider") return s(68);
        if (multiLineSelect) return Math.max(s(66), selectFlow.implicitHeight + s(40));
        return s(50);
    }

    // Soft staggered entrance when opening a category (capped so long lists stay snappy)
    opacity: animateIn ? 0 : 1
    transform: Translate { id: shift; y: row.animateIn ? row.s(10) : 0 }
    SequentialAnimation {
        running: row.animateIn
        PauseAnimation { duration: Math.min(row.order, 10) * 20 }
        ParallelAnimation {
            NumberAnimation { target: row; property: "opacity"; to: 1; duration: 240; easing.type: Easing.OutCubic }
            NumberAnimation { target: shift; property: "y"; to: 0; duration: 340; easing.type: Easing.OutExpo }
        }
    }

    // ---- Section Subheader ----
    Item {
        visible: row.isHeader
        anchors.fill: parent

        PluginText {
            id: hdrText
            x: row.s(4)
            anchors.bottom: parent.bottom
            anchors.bottomMargin: row.s(5)
            text: row.spec ? row.tr(row.spec.key) : ""
            color: row.accent
            font.pixelSize: row.s(11)
            font.bold: true
            font.letterSpacing: 0.6
        }

        Rectangle {
            x: hdrText.x + hdrText.implicitWidth + row.s(10)
            width: Math.max(0, parent.width - x - row.s(4))
            height: 1
            anchors.verticalCenter: hdrText.verticalCenter
            color: row.theme ? Qt.alpha(row.theme.surface2, 0.55) : "transparent"
        }
    }

    // ---- Interactive Setting Card ----
    Rectangle {
        id: card
        visible: !row.isHeader
        anchors.fill: parent
        radius: row.s(12)
        color: row.theme ? (hover.hovered ? row.theme.surface1 : row.theme.surface0) : "gray"
        border.width: row.pending ? 1 : 0
        border.color: row.pending ? Qt.alpha(row.pendingColor, 0.55) : "transparent"
        Behavior on color { ColorAnimation { duration: 180 } }
        Behavior on border.color { ColorAnimation { duration: 180 } }
        HoverHandler { id: hover }

        // Title label
        PluginText {
            id: label
            x: row.s(18)
            y: (row.spec && (row.spec.type === "slider" || row.multiLineSelect)) ? row.s(11) : (card.height - height) / 2
            width: {
                if (!row.spec) return card.width - row.s(36);
                if (row.spec.type === "slider") return card.width - row.s(100);
                if (row.multiLineSelect) return card.width - row.s(36);
                if (row.spec.type === "switch") return card.width - row.s(86);
                if (row.spec.type === "color") return card.width - row.s(190);
                if (row.spec.type === "text") return card.width - row.s(250);
                return card.width - row.s(240);
            }
            elide: Text.ElideRight
            text: row.spec ? row.tr(row.spec.key) : ""
            font.pixelSize: row.s(13)
        }

        // Indicator dot: peach = unsaved pending edit, mauve = saved plugin override. Click to revert/clear.
        Rectangle {
            x: row.s(6)
            y: (row.spec && (row.spec.type === "slider" || row.multiLineSelect)) ? row.s(16) : (card.height - height) / 2
            width: row.s(6)
            height: width
            radius: width / 2
            color: row.pending ? row.pendingColor : row.accent
            scale: row.showDot ? 1 : 0
            Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack } }
            Behavior on color { ColorAnimation { duration: 180 } }
            MouseArea {
                anchors.fill: parent
                anchors.margins: -row.s(8)
                enabled: row.showDot
                cursorShape: Qt.PointingHandCursor
                onClicked: row.cleared()
            }
        }

        // ---- Switch ----
        Rectangle {
            visible: row.spec && row.spec.type === "switch"
            anchors.right: parent.right
            anchors.rightMargin: row.s(14)
            anchors.verticalCenter: parent.verticalCenter
            width: row.s(44)
            height: row.s(24)
            radius: height / 2
            opacity: row.known ? 1 : 0.5
            color: row.value === true ? row.accent : (row.theme ? row.theme.surface2 : "gray")
            Behavior on color { ColorAnimation { duration: 220 } }
            Rectangle {
                x: row.value === true ? parent.width - width - row.s(3) : row.s(3)
                anchors.verticalCenter: parent.verticalCenter
                width: tap.pressed ? row.s(22) : row.s(18)
                height: row.s(18)
                radius: height / 2
                color: row.theme ? row.theme.crust : "black"
                Behavior on x { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                Behavior on width { NumberAnimation { duration: 110 } }
            }
            MouseArea {
                id: tap
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: row.edited(row.value !== true)
            }
        }

        // ---- Slider ----
        Item {
            id: slider
            visible: row.spec && row.spec.type === "slider"
            x: row.s(18)
            y: row.s(38)
            width: card.width - row.s(36)
            height: row.s(20)
            property real dragged: 0
            readonly property real minVal: row.spec && row.spec.min !== undefined ? row.spec.min : 0
            readonly property real maxVal: row.spec && row.spec.max !== undefined ? row.spec.max : 100
            readonly property real stepVal: row.spec && row.spec.step ? row.spec.step : 1
            readonly property real shown: drag.pressed ? dragged : (row.known ? Number(row.value) : minVal)
            readonly property real part: maxVal > minVal ? Math.max(0, Math.min(1, (shown - minVal) / (maxVal - minVal))) : 0

            function formatVal(v) {
                const prec = stepVal < 0.01 ? 3 : (stepVal < 0.1 ? 2 : (stepVal < 1 ? 2 : 0));
                const s = prec > 0 ? Number(v).toFixed(prec).replace(/\.?0+$/, "") : String(Math.round(v));
                return row.spec && row.spec.unit ? s + " " + row.spec.unit : s;
            }

            function pick(mx) {
                const raw = minVal + Math.max(0, Math.min(1, mx / width)) * (maxVal - minVal);
                dragged = Math.round(Math.round(raw / stepVal) * stepVal * 10000) / 10000;
            }

            PluginText {
                anchors.right: parent.right
                y: -row.s(27)
                text: row.known || drag.pressed ? slider.formatVal(slider.shown) : row.tr("unknown")
                color: row.pending ? row.pendingColor : (row.theme ? row.theme.subtext0 : "gray")
                font.pixelSize: row.s(12)
                font.bold: row.pending
                Behavior on color { ColorAnimation { duration: 180 } }
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: row.s(6)
                radius: height / 2
                color: row.theme ? row.theme.surface2 : "gray"
                Rectangle {
                    width: parent.width * slider.part
                    height: parent.height
                    radius: parent.radius
                    color: row.accent
                    Behavior on width { enabled: !drag.pressed; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                }
            }

            Rectangle {
                x: slider.width * slider.part - width / 2
                anchors.verticalCenter: parent.verticalCenter
                width: row.s(14)
                height: width
                radius: width / 2
                color: row.accent
                scale: drag.pressed ? 1.3 : 1
                Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on x { enabled: !drag.pressed; NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            }

            MouseArea {
                id: drag
                anchors.fill: parent
                preventStealing: true
                cursorShape: Qt.PointingHandCursor
                onPressed: mouse => slider.pick(mouse.x)
                onPositionChanged: mouse => slider.pick(mouse.x)
                onReleased: row.edited(slider.dragged)
            }
        }

        // ---- Segmented / Pill Select (inline for short 2-3 options) ----
        Row {
            visible: row.spec && row.spec.type === "select" && !row.multiLineSelect
            anchors.right: parent.right
            anchors.rightMargin: row.s(14)
            anchors.verticalCenter: parent.verticalCenter
            spacing: row.s(4)

            Repeater {
                model: (row.spec && row.spec.type === "select" && !row.multiLineSelect && row.spec.options) ? row.spec.options : []
                Rectangle {
                    id: optPillInline
                    required property var modelData
                    readonly property var optVal: (typeof modelData === "object" && modelData !== null) ? modelData.value : modelData
                    readonly property string optText: (typeof modelData === "object" && modelData !== null)
                        ? row.tr(modelData.label)
                        : row.tr("opt_" + String(modelData))
                    readonly property bool selected: row.known && String(row.value) === String(optVal)

                    width: optLabelInline.implicitWidth + row.s(16)
                    height: row.s(26)
                    radius: row.s(8)
                    color: selected
                        ? row.accent
                        : (optAreaInline.containsMouse
                            ? (row.theme ? row.theme.surface2 : "transparent")
                            : (row.theme ? row.theme.crust : "transparent"))
                    Behavior on color { ColorAnimation { duration: 160 } }

                    PluginText {
                        id: optLabelInline
                        anchors.centerIn: parent
                        text: optPillInline.optText
                        color: optPillInline.selected
                            ? (row.theme ? row.theme.crust : "black")
                            : (row.theme ? row.theme.text : "white")
                        font.pixelSize: row.s(11)
                        font.bold: optPillInline.selected
                        Behavior on color { ColorAnimation { duration: 160 } }
                    }

                    MouseArea {
                        id: optAreaInline
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: row.edited(optPillInline.optVal)
                    }
                }
            }
        }

        // ---- Wrapped Pill Select (for 4+ options or longer labels) ----
        Flow {
            id: selectFlow
            visible: row.spec && row.spec.type === "select" && row.multiLineSelect
            x: row.s(18)
            y: row.s(34)
            width: card.width - row.s(36)
            spacing: row.s(4)

            Repeater {
                model: (row.spec && row.spec.type === "select" && row.multiLineSelect && row.spec.options) ? row.spec.options : []
                Rectangle {
                    id: optPill
                    required property var modelData
                    readonly property var optVal: (typeof modelData === "object" && modelData !== null) ? modelData.value : modelData
                    readonly property string optText: (typeof modelData === "object" && modelData !== null)
                        ? row.tr(modelData.label)
                        : row.tr("opt_" + String(modelData))
                    readonly property bool selected: row.known && String(row.value) === String(optVal)

                    width: optLabel.implicitWidth + row.s(16)
                    height: row.s(26)
                    radius: row.s(8)
                    color: selected
                        ? row.accent
                        : (optArea.containsMouse
                            ? (row.theme ? row.theme.surface2 : "transparent")
                            : (row.theme ? row.theme.crust : "transparent"))
                    Behavior on color { ColorAnimation { duration: 160 } }

                    PluginText {
                        id: optLabel
                        anchors.centerIn: parent
                        text: optPill.optText
                        color: optPill.selected
                            ? (row.theme ? row.theme.crust : "black")
                            : (row.theme ? row.theme.text : "white")
                        font.pixelSize: row.s(11)
                        font.bold: optPill.selected
                        Behavior on color { ColorAnimation { duration: 160 } }
                    }

                    MouseArea {
                        id: optArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: row.edited(optPill.optVal)
                    }
                }
            }
        }

        // ---- Color Picker / Hex Input ----
        Row {
            visible: row.spec && row.spec.type === "color"
            anchors.right: parent.right
            anchors.rightMargin: row.s(14)
            anchors.verticalCenter: parent.verticalCenter
            spacing: row.s(8)

            Rectangle {
                width: row.s(26)
                height: row.s(26)
                radius: row.s(8)
                anchors.verticalCenter: parent.verticalCenter
                color: {
                    const hex = colorInput.text.trim();
                    if (/^#[0-9A-Fa-f]{6}$/.test(hex)) return hex;
                    if (/^#[0-9A-Fa-f]{8}$/.test(hex)) {
                        // Qt color format is #AARRGGBB, our hex is #RRGGBBAA
                        return "#" + hex.slice(7, 9) + hex.slice(1, 7);
                    }
                    return "transparent";
                }
                border.width: 1
                border.color: row.theme ? row.theme.surface2 : "transparent"
            }

            Rectangle {
                width: row.s(126)
                height: row.s(30)
                radius: row.s(8)
                color: row.theme ? row.theme.crust : "black"
                border.width: 1
                border.color: {
                    if (!colorInput.activeFocus) return "transparent";
                    return /^#[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?$/.test(colorInput.text.trim())
                        ? row.accent
                        : (row.theme ? row.theme.red : "red");
                }
                Behavior on border.color { ColorAnimation { duration: 160 } }

                TextInput {
                    id: colorInput
                    anchors.fill: parent
                    anchors.margins: row.s(6)
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    color: row.theme ? row.theme.text : "white"
                    font.family: row.theme ? row.theme.fontFamily : ""
                    font.pixelSize: row.s(12)
                    selectByMouse: true
                    validator: RegularExpressionValidator { regularExpression: /#?[0-9A-Fa-f]{0,8}/ }
                    Binding on text {
                        when: !colorInput.activeFocus
                        value: row.known ? String(row.value) : ""
                    }
                    onTextEdited: {
                        let t = text.trim();
                        if (!t.startsWith("#") && /^[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?$/.test(t)) t = "#" + t;
                        if (/^#[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?$/.test(t)) {
                            const norm = (t.length === 7 ? t + "ff" : t).toLowerCase();
                            if (norm !== (row.known ? String(row.value).toLowerCase() : "")) row.edited(norm);
                        }
                    }
                }
            }
        }

        // ---- Text Input ----
        Rectangle {
            visible: row.spec && row.spec.type === "text"
            anchors.right: parent.right
            anchors.rightMargin: row.s(14)
            anchors.verticalCenter: parent.verticalCenter
            width: row.s(220)
            height: row.s(30)
            radius: row.s(8)
            color: row.theme ? row.theme.crust : "black"
            border.width: 1
            border.color: input.activeFocus ? row.accent : "transparent"
            Behavior on border.color { ColorAnimation { duration: 180 } }

            TextInput {
                id: input
                anchors.fill: parent
                anchors.margins: row.s(7)
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                color: row.theme ? row.theme.text : "white"
                font.family: row.theme ? row.theme.fontFamily : ""
                font.pixelSize: row.s(12)
                selectByMouse: true
                validator: RegularExpressionValidator { regularExpression: /[A-Za-z0-9_:,()+\-./ ]{0,160}/ }
                Binding on text {
                    when: !input.activeFocus
                    value: row.known ? String(row.value) : ""
                }
                onTextEdited: {
                    const cur = row.known ? String(row.value) : "";
                    if (text !== cur) row.edited(text);
                }
            }
        }
    }
}
