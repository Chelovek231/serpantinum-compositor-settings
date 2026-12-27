import QtQuick
import QtQuick.Layouts
import qs.sdk
import qs.reusables

// One setting row built from Serpantinum's SettingsRow and SDK controls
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

    implicitHeight: isHeader ? s(28) : settingsRow.implicitHeight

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

    // ---- Section heading (sentence case, subtext0) ----
    Item {
        visible: row.isHeader
        anchors.fill: parent

        PluginText {
            x: row.s(4)
            anchors.bottom: parent.bottom
            anchors.bottomMargin: row.s(4)
            text: row.spec ? row.tr(row.spec.key) : ""
            color: row.theme ? row.theme.subtext0 : "transparent"
            font.pixelSize: row.s(12)
            font.bold: true
        }
    }

    // ---- Native Serpantinum SettingsRow ----
    SettingsRow {
        id: settingsRow
        visible: !row.isHeader
        width: row.width
        searchable: false
        stackBelowWidth: 0
        title: row.spec ? row.tr(row.spec.key) : ""
        baseColor: row.theme ? (row.pending ? row.theme.surface1 : row.theme.surface0) : "transparent"
        hoverColor: row.theme ? row.theme.surface1 : "transparent"
        borderWidth: 0
        borderColor: "transparent"
        verticalPadding: row.s(10)
        horizontalPadding: row.s(14)
        bottomSpacing: row.s(8)

        titleBadge: Component {
            Item {
                visible: row.showDot
                implicitWidth: row.showDot ? row.s(16) : 0
                implicitHeight: row.s(16)

                Rectangle {
                    anchors.centerIn: parent
                    width: row.s(7)
                    height: width
                    radius: width / 2
                    color: row.pending ? row.pendingColor : row.accent
                    scale: row.showDot ? 1 : 0
                    Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
                    Behavior on color { ColorAnimation { duration: 160 } }
                }

                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -row.s(4)
                    enabled: row.showDot
                    cursorShape: Qt.PointingHandCursor
                    onClicked: row.cleared()
                }
            }
        }

        // ---- Switch ----
        PluginSwitch {
            id: swControl
            visible: row.spec && row.spec.type === "switch"
            plugin: row.plugin
            checked: row.value === true
            opacity: row.known ? 1.0 : 0.55
            baseColor: row.theme ? (row.pending ? row.theme.surface2 : row.theme.surface1) : "transparent"
            onToggled: val => row.edited(val)
        }

        // ---- Slider readout (slider itself sits full-width in bottomContent) ----
        PluginText {
            visible: row.spec && row.spec.type === "slider"
            textFormat: Text.PlainText
            text: (row.known || sliderControl.isDragging)
                ? row.formatSlider(sliderControl.isDragging ? sliderControl.dragPreview : Number(row.value))
                : row.tr("unknown")
            color: row.pending ? row.pendingColor : (row.theme ? row.theme.subtext0 : "transparent")
            font.pixelSize: row.s(12)
            font.bold: row.pending
        }

        // ---- Dropdown select ----
        PluginDropdown {
            visible: row.spec && row.spec.type === "select"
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

        // ---- Color swatch + PluginInput ----
        Row {
            visible: row.spec && row.spec.type === "color"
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

        // ---- Text field ----
        PluginInput {
            id: textInput
            visible: row.spec && row.spec.type === "text"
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

        // ---- Slider in bottomContent ----
        bottomContent: [
            PluginSlider {
                id: sliderControl
                visible: row.spec && row.spec.type === "slider"
                Layout.fillWidth: true
                plugin: row.plugin
                from: (row.spec && row.spec.min !== undefined) ? row.spec.min : 0
                to: (row.spec && row.spec.max !== undefined) ? row.spec.max : 100
                stepSize: (row.spec && row.spec.step) ? row.spec.step : 1
                defaultValue: from
                backgroundColor: row.theme ? (row.pending ? row.theme.surface2 : row.theme.surface1) : "transparent"
                valueFormatter: v => row.formatSlider(v)
                Binding on value {
                    when: !sliderControl.isDragging
                    value: row.known ? Number(row.value) : sliderControl.from
                }
                onMoved: val => {
                    if (!isDragging) row.edited(row.roundStep(val));
                }
                onDragFinished: row.edited(row.roundStep(sliderControl.value))
            }
        ]
    }
}
