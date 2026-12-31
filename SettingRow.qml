import QtQuick
import QtQuick.Layouts
import qs.sdk
import qs.reusables

// Lightweight setting row: loads ONLY the single SDK control needed for spec.type
Item {
    id: row

    property var plugin: null
    property var spec: null
    property var value: undefined
    property bool changed: false
    property bool pending: false
    signal edited(var value)
    signal cleared()
    signal jumped()

    function s(v) { return plugin ? plugin.s(v) : v; }
    function tr(k) { return plugin ? plugin.t(k, k) : k; }
    readonly property var theme: plugin ? plugin.theme : null
    readonly property real elementOpacity: (theme && theme.elementOpacity !== undefined) ? theme.elementOpacity : 1.0
    readonly property bool liquidGlass: theme ? Boolean(theme.liquidGlass) : false
    function surf(c) { return liquidGlass ? c : Qt.alpha(c, elementOpacity); }
    readonly property bool isHeader: spec && spec.type === "header"
    readonly property bool known: value !== undefined && value !== null
    readonly property color accent: theme ? theme.mauve : "transparent"
    readonly property color pendingColor: theme ? theme.peach : "transparent"
    readonly property bool showDot: !isHeader && (changed || pending)

    property bool sliderDragging: false
    property real sliderDragVal: 0

    readonly property var optionValues: {
        if (!spec || spec.type !== "select" || !spec.options) return [];
        return spec.options.map(o => (typeof o === "object" && o !== null) ? o.value : o);
    }
    readonly property var optionLabels: {
        if (!spec || spec.type !== "select" || !spec.options) return [];
        return spec.options.map(o => (typeof o === "object" && o !== null) ? tr(o.label) : tr("opt_" + String(o)));
    }
    readonly property int selectedIndex: {
        if (!known || !optionValues.length) return -1;
        const cur = String(value);
        for (let i = 0; i < optionValues.length; i++) {
            if (String(optionValues[i]) === cur) return i;
        }
        return -1;
    }

    function roundStep(v) {
        const step = (spec && spec.step) ? spec.step : 1;
        const minV = (spec && spec.min !== undefined) ? spec.min : 0;
        const maxV = (spec && spec.max !== undefined) ? spec.max : 100;
        const clamped = Math.max(minV, Math.min(maxV, Number(v)));
        return Math.round(Math.round(clamped / step) * step * 10000) / 10000;
    }

    function formatSlider(v) {
        const step = (spec && spec.step) ? spec.step : 1;
        const prec = step < 0.01 ? 3 : (step < 1 ? 2 : 0);
        const sVal = prec > 0 ? Number(v).toFixed(prec).replace(/\.?0+$/, "") : String(Math.round(v));
        return (spec && spec.unit) ? (sVal + " " + spec.unit) : sVal;
    }

    implicitHeight: isHeader ? s(28) : (rowLoader.item ? rowLoader.item.implicitHeight : s(52))

    // ---- Section heading (sentence case, subtext0) ----
    PluginText {
        visible: row.isHeader
        x: row.s(4)
        anchors.bottom: parent.bottom
        anchors.bottomMargin: row.s(4)
        text: row.spec ? row.tr(row.spec.key) : ""
        color: row.theme ? row.theme.subtext0 : "transparent"
        font.pixelSize: row.s(12)
        font.bold: true
    }

    // ---- Only instantiate SettingsRow for actual settings; separate slider vs non-slider so non-slider rows have no empty bottomContent strip ----
    Loader {
        id: rowLoader
        active: !row.isHeader && row.spec !== null
        width: row.width
        sourceComponent: (row.spec && row.spec.type === "slider") ? sliderRowComp : simpleRowComp
    }

    Component {
        id: simpleRowComp

        SettingsRow {
            width: row.width
            searchable: false
            stackBelowWidth: 0
            title: row.spec ? row.tr(row.spec.key) : ""
            baseColor: row.theme ? row.surf(row.pending ? row.theme.surface1 : row.theme.surface0) : "transparent"
            hoverColor: row.theme ? row.surf(row.pending ? row.theme.surface2 : row.theme.surface1) : "transparent"
            borderWidth: 0
            borderColor: "transparent"
            verticalPadding: row.s(10)
            horizontalPadding: row.s(14)

            titleBadge: row.showDot ? dotComp : null

            Loader {
                sourceComponent: {
                    if (!row.spec) return null;
                    if (row.spec.type === "switch") return switchComp;
                    if (row.spec.type === "select") return selectComp;
                    if (row.spec.type === "color") return colorComp;
                    if (row.spec.type === "text") return textComp;
                    if (row.spec.type === "jump") return jumpComp;
                    return null;
                }
            }
        }
    }

    Component {
        id: sliderRowComp

        SettingsRow {
            width: row.width
            searchable: false
            stackBelowWidth: 0
            title: row.spec ? row.tr(row.spec.key) : ""
            baseColor: row.theme ? row.surf(row.pending ? row.theme.surface1 : row.theme.surface0) : "transparent"
            hoverColor: row.theme ? row.surf(row.pending ? row.theme.surface2 : row.theme.surface1) : "transparent"
            borderWidth: 0
            borderColor: "transparent"
            verticalPadding: row.s(10)
            horizontalPadding: row.s(14)
            bottomSpacing: row.s(8)

            titleBadge: row.showDot ? dotComp : null

            Loader {
                sourceComponent: sliderReadoutComp
            }

            bottomContent: [
                Loader {
                    Layout.fillWidth: true
                    sourceComponent: sliderComp
                }
            ]
        }
    }

    Component {
        id: jumpComp
        PluginButton {
            text: row.tr("open_tab")
            implicitHeight: Math.round(row.s(30))
            accentColor: row.theme ? row.theme.surface1 : "transparent"
            textColor: row.theme ? row.theme.text : "transparent"
            onClicked: row.jumped()
        }
    }

    Component {
        id: dotComp
        Item {
            implicitWidth: row.s(16)
            implicitHeight: row.s(16)
            Rectangle {
                anchors.centerIn: parent
                width: row.s(7)
                height: width
                radius: width / 2
                color: row.pending ? row.pendingColor : row.accent
                Behavior on color { ColorAnimation { duration: 160 } }
            }
            MouseArea {
                anchors.fill: parent
                anchors.margins: -row.s(4)
                cursorShape: Qt.PointingHandCursor
                onClicked: row.cleared()
            }
        }
    }

    Component {
        id: switchComp
        PluginSwitch {
            plugin: row.plugin
            checked: row.value === true
            opacity: row.known ? 1.0 : 0.55
            baseColor: row.theme ? (row.pending ? row.theme.surface2 : row.theme.surface1) : "transparent"
            onToggled: val => row.edited(val)
        }
    }

    Component {
        id: sliderReadoutComp
        PluginText {
            textFormat: Text.PlainText
            text: (row.known || row.sliderDragging)
                ? row.formatSlider(row.sliderDragging ? row.sliderDragVal : Number(row.value))
                : row.tr("unknown")
            color: row.pending ? row.pendingColor : (row.theme ? row.theme.subtext0 : "transparent")
            font.pixelSize: row.s(12)
            font.bold: row.pending
        }
    }

    Component {
        id: sliderComp
        PluginSlider {
            id: sl
            property real lastMovedVal: NaN
            plugin: row.plugin
            from: (row.spec && row.spec.min !== undefined) ? row.spec.min : 0
            to: (row.spec && row.spec.max !== undefined) ? row.spec.max : 100
            stepSize: (row.spec && row.spec.step) ? row.spec.step : 1
            defaultValue: from
            backgroundColor: row.theme ? (row.pending ? row.theme.surface2 : row.theme.surface1) : "transparent"
            valueFormatter: v => row.formatSlider(v)
            Binding on value {
                when: !sl.isDragging && isNaN(sl.lastMovedVal)
                value: row.known ? Number(row.value) : sl.from
            }
            onIsDraggingChanged: {
                row.sliderDragging = isDragging;
                if (isDragging) row.sliderDragVal = sl.dragPreview;
            }
            onDragPreviewChanged: if (isDragging) row.sliderDragVal = dragPreview
            onMoved: val => {
                if (isDragging) {
                    sl.lastMovedVal = val;
                    row.sliderDragVal = val;
                } else {
                    sl.lastMovedVal = NaN;
                    row.edited(row.roundStep(val));
                }
            }
            onDragFinished: {
                const target = isNaN(sl.lastMovedVal) ? sl.value : sl.lastMovedVal;
                sl.lastMovedVal = NaN;
                row.edited(row.roundStep(target));
            }
        }
    }

    Component {
        id: selectComp
        PluginDropdown {
            plugin: row.plugin
            implicitWidth: Math.round(row.s(190))
            options: row.optionLabels
            currentIndex: row.selectedIndex
            baseColor: row.theme ? (row.pending ? row.theme.surface2 : row.theme.surface1) : "transparent"
            hoverColor: row.theme ? row.theme.surface2 : "transparent"
            dropdownColor: row.theme ? row.theme.surface0 : "transparent"
            borderColor: "transparent"
            onSelected: idx => {
                if (idx >= 0 && idx < row.optionValues.length) {
                    row.edited(row.optionValues[idx]);
                }
            }
        }
    }

    Component {
        id: colorComp
        Row {
            spacing: row.s(8)
            Rectangle {
                width: row.s(28)
                height: row.s(28)
                radius: row.theme ? Math.min(row.s(8), row.theme.borderRadius) : row.s(8)
                anchors.verticalCenter: parent.verticalCenter
                color: {
                    const hex = colorInput.text.trim();
                    if (/^#[0-9A-Fa-f]{6}$/.test(hex)) return hex;
                    if (/^#[0-9A-Fa-f]{8}$/.test(hex)) return "#" + hex.slice(7, 9) + hex.slice(1, 7);
                    return row.theme ? row.theme.surface2 : "transparent";
                }
            }
            PluginInput {
                id: colorInput
                plugin: row.plugin
                implicitWidth: Math.round(row.s(132))
                baseColor: row.theme ? (row.pending ? row.theme.surface2 : row.theme.surface1) : "transparent"
                borderColor: "transparent"
                hasError: hasFocus && text.trim().length > 0 && !/^#?[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?$/.test(text.trim())
                validator: RegularExpressionValidator { regularExpression: /#?[0-9A-Fa-f]{0,8}/ }
                Binding on text {
                    when: !colorInput.hasFocus
                    value: row.known ? String(row.value) : ""
                }
                onTextEdited: newText => {
                    let t = newText.trim();
                    if (!t.startsWith("#") && /^[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?$/.test(t)) t = "#" + t;
                    if (/^#[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?$/.test(t)) {
                        const norm = (t.length === 7 ? t + "ff" : t).toLowerCase();
                        if (norm !== (row.known ? String(row.value).toLowerCase() : "")) row.edited(norm);
                    }
                }
            }
        }
    }

    Component {
        id: textComp
        PluginInput {
            id: textInput
            plugin: row.plugin
            implicitWidth: Math.round(row.s(220))
            baseColor: row.theme ? (row.pending ? row.theme.surface2 : row.theme.surface1) : "transparent"
            borderColor: "transparent"
            validator: RegularExpressionValidator { regularExpression: /[A-Za-z0-9_:,()+\-./ ]{0,160}/ }
            Binding on text {
                when: !textInput.hasFocus
                value: row.known ? String(row.value) : ""
            }
            onTextEdited: newText => {
                const cur = row.known ? String(row.value) : "";
                if (newText !== cur) row.edited(newText);
            }
        }
    }
}
