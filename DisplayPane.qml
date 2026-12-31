import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.sdk
import qs.reusables

// Display / Monitor settings tab (resolution, refresh rate, aspect ratio, scale, rotation)
Flickable {
    id: pane

    property var plugin: null
    property var monitors: []
    property var savedMonitors: ({})
    property var draftMonitors: ({})
    property bool hasInputFocus: false
    signal monitorEdited(string name, var cfg)
    signal monitorCleared(string name)

    function s(v) { return plugin ? plugin.s(v) : v; }
    function tr(k) { return plugin ? plugin.t(k, k) : k; }
    readonly property var theme: plugin ? plugin.theme : null
    readonly property real elementOpacity: (theme && theme.elementOpacity !== undefined) ? theme.elementOpacity : 1.0
    readonly property bool liquidGlass: theme ? Boolean(theme.liquidGlass) : false
    function surf(c) { return liquidGlass ? c : Qt.alpha(c, elementOpacity); }
    readonly property color accent: theme ? theme.mauve : "transparent"
    readonly property color pendingColor: theme ? theme.peach : "transparent"

    property int selectedIndex: 0
    property string aspectFilter: ""
    property bool customMode: false
    property bool scaleDragging: false
    property real scaleDragVal: 1.0

    clip: true
    boundsBehavior: Flickable.StopAtBounds
    contentWidth: col.width
    contentHeight: col.implicitHeight + s(8)

    ScrollBar.vertical: StyledScrollBar {
        id: displayVBar
        visible: size < 1.0
        policy: ScrollBar.AsNeeded
        hoveredActive: true
        hoverEnabled: true
        leftPadding: pane.s(4)
        rightPadding: pane.s(1)
        barWidth: (pressed || hovered) ? pane.s(6) : pane.s(5)
        barColor: !pane.theme ? "transparent"
            : (pressed ? pane.theme.mauve : (hovered ? pane.theme.overlay0 : pane.theme.surface2))
        Behavior on barWidth { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        Behavior on barColor { ColorAnimation { duration: 120 } }
    }

    function positionViewAtBeginning() {
        contentY = 0;
    }

    function gcd(a, b) {
        a = Math.abs(Math.round(a));
        b = Math.abs(Math.round(b));
        while (b) { const t = a % b; a = b; b = t; }
        return a || 1;
    }

    function aspectLabel(w, h) {
        if (!w || !h) return "";
        const ratio = w / h;
        const known = [
            [16 / 9, "16:9"],
            [16 / 10, "16:10"],
            [21 / 9, "21:9"],
            [32 / 9, "32:9"],
            [4 / 3, "4:3"],
            [5 / 4, "5:4"],
            [3 / 2, "3:2"],
            [5 / 3, "5:3"],
            [9 / 16, "9:16"],
            [10 / 16, "10:16"],
            [3 / 4, "3:4"]
        ];
        for (let i = 0; i < known.length; i++) {
            if (Math.abs(ratio - known[i][0]) < 0.03) return known[i][1];
        }
        const g = gcd(w, h);
        return Math.round(w / g) + ":" + Math.round(h / g);
    }

    function formatHz(hz) {
        const n = Number(hz);
        if (!isFinite(n)) return "";
        const rounded = Math.round(n * 100) / 100;
        const str = (Math.abs(rounded - Math.round(rounded)) < 0.005)
            ? String(Math.round(rounded))
            : rounded.toFixed(2).replace(/\.?0+$/, "");
        return str + " Hz";
    }

    function formatScale(sc) {
        const n = Number(sc);
        if (!isFinite(n)) return "1×";
        return n.toFixed(2).replace(/\.?0+$/, "") + "×";
    }

    readonly property var currentMonitor: {
        if (!monitors || !monitors.length) return null;
        return monitors[Math.min(selectedIndex, monitors.length - 1)];
    }
    readonly property string monitorName: currentMonitor ? String(currentMonitor.name || "") : ""

    readonly property bool isPending: monitorName !== "" && Object.prototype.hasOwnProperty.call(draftMonitors || ({}), monitorName)
    readonly property bool isPendingClear: isPending && draftMonitors[monitorName] === null
    readonly property bool isSaved: monitorName !== "" && Object.prototype.hasOwnProperty.call(savedMonitors || ({}), monitorName) && !isPendingClear
    readonly property bool showDot: isPending || isSaved

    readonly property var effectiveCfg: {
        if (!currentMonitor) return { width: 1920, height: 1080, refresh: 60, x: 0, y: 0, scale: 1.0, transform: 0 };
        const base = {
            width: Number(currentMonitor.width || 1920),
            height: Number(currentMonitor.height || 1080),
            refresh: Number(currentMonitor.refresh || 60),
            x: currentMonitor.x !== undefined ? Number(currentMonitor.x) : 0,
            y: currentMonitor.y !== undefined ? Number(currentMonitor.y) : 0,
            scale: Number(currentMonitor.scale || 1.0),
            transform: Number(currentMonitor.transform || 0)
        };
        if (isPending) {
            if (draftMonitors[monitorName] === null) return base;
            return Object.assign({}, base, draftMonitors[monitorName]);
        }
        if (Object.prototype.hasOwnProperty.call(savedMonitors || ({}), monitorName)) {
            return Object.assign({}, base, savedMonitors[monitorName]);
        }
        return base;
    }

    readonly property int effectiveRotation: Math.max(0, Math.min(3, Math.round(effectiveCfg.transform || 0) % 4))
    readonly property bool effectiveFlipped: Math.round(effectiveCfg.transform || 0) >= 4

    readonly property string effectiveAspect: aspectLabel(effectiveCfg.width, effectiveCfg.height)

    onEffectiveAspectChanged: {
        if (aspectFilter !== "" && effectiveAspect !== aspectFilter) {
            aspectFilter = "";
        }
    }

    // Unique aspect ratios from hardware modes (ordered from highest resolution down)
    readonly property var aspectValues: {
        const out = [""];
        if (!currentMonitor || !currentMonitor.modes) return out;
        for (let i = 0; i < currentMonitor.modes.length; i++) {
            const a = String(currentMonitor.modes[i].aspect || "");
            if (a && out.indexOf(a) < 0) out.push(a);
        }
        return out;
    }
    readonly property var aspectLabels: aspectValues.map(a => a === "" ? pane.tr("mon_aspect_all") : a)
    readonly property int aspectIndex: {
        const idx = aspectValues.indexOf(aspectFilter);
        return idx >= 0 ? idx : 0;
    }

    // Deduplicated resolutions matching current aspect filter
    readonly property var resolutionList: {
        const out = [];
        const seen = ({});
        const modes = (currentMonitor && currentMonitor.modes) ? currentMonitor.modes : [];
        for (let i = 0; i < modes.length; i++) {
            const m = modes[i];
            if (aspectFilter && m.aspect !== aspectFilter) continue;
            const key = m.width + "x" + m.height;
            if (!seen[key]) {
                seen[key] = true;
                out.push({ width: m.width, height: m.height, aspect: m.aspect });
            }
        }
        // Keep current effective resolution visible if it matches the filter (or no filter)
        const curKey = effectiveCfg.width + "x" + effectiveCfg.height;
        if (!seen[curKey] && (!aspectFilter || effectiveAspect === aspectFilter)) {
            out.unshift({ width: effectiveCfg.width, height: effectiveCfg.height, aspect: effectiveAspect });
        }
        return out;
    }
    readonly property var resolutionLabels: resolutionList.map(r => r.width + " × " + r.height + (r.aspect ? ("  (" + r.aspect + ")") : ""))
    readonly property int resolutionIndex: {
        for (let i = 0; i < resolutionList.length; i++) {
            if (resolutionList[i].width === effectiveCfg.width && resolutionList[i].height === effectiveCfg.height) {
                return i;
            }
        }
        return -1;
    }

    // Available refresh rates for the effective resolution
    readonly property var refreshList: {
        const out = [];
        const modes = (currentMonitor && currentMonitor.modes) ? currentMonitor.modes : [];
        for (let i = 0; i < modes.length; i++) {
            const m = modes[i];
            if (m.width === effectiveCfg.width && m.height === effectiveCfg.height) {
                if (out.indexOf(m.refresh) < 0) out.push(m.refresh);
            }
        }
        if (out.length === 0) {
            out.push(effectiveCfg.refresh);
        } else {
            let found = false;
            for (let j = 0; j < out.length; j++) {
                if (Math.abs(out[j] - effectiveCfg.refresh) < 0.0005) { found = true; break; }
            }
            if (!found) out.push(effectiveCfg.refresh);
        }
        out.sort((a, b) => b - a);
        return out;
    }
    readonly property var refreshLabels: refreshList.map(r => pane.formatHz(r))
    readonly property int refreshIndex: {
        let best = -1;
        let bestDiff = 1e9;
        for (let i = 0; i < refreshList.length; i++) {
            const d = Math.abs(refreshList[i] - effectiveCfg.refresh);
            if (d < bestDiff) { bestDiff = d; best = i; }
        }
        return bestDiff < 0.002 ? best : 0;
    }

    readonly property var rotationLabels: ["0°", "90°", "180°", "270°"]

    readonly property var monitorLabels: (monitors || []).map(m => m.name + " (" + m.width + "×" + m.height + ")")

    onSelectedIndexChanged: {
        aspectFilter = "";
    }

    onMonitorsChanged: {
        if (monitors && selectedIndex >= monitors.length) selectedIndex = 0;
    }

    function matchesHardwareMode(w, h, hz) {
        const modes = (currentMonitor && currentMonitor.modes) ? currentMonitor.modes : [];
        for (let i = 0; i < modes.length; i++) {
            const m = modes[i];
            if (m.width === w && m.height === h && Math.abs(m.refresh - hz) < 0.002) return true;
        }
        return false;
    }

    function commitPatch(patch) {
        if (!monitorName) return;
        const w = Math.round(patch.width !== undefined ? patch.width : effectiveCfg.width);
        const h = Math.round(patch.height !== undefined ? patch.height : effectiveCfg.height);
        const hz = Math.round((patch.refresh !== undefined ? patch.refresh : effectiveCfg.refresh) * 1000) / 1000;
        const next = {
            width: w,
            height: h,
            refresh: hz,
            x: Math.round(effectiveCfg.x || 0),
            y: Math.round(effectiveCfg.y || 0),
            scale: Math.round((patch.scale !== undefined ? patch.scale : effectiveCfg.scale) * 100) / 100,
            transform: Math.round(patch.transform !== undefined ? patch.transform : effectiveCfg.transform) % 8
        };
        if (!matchesHardwareMode(w, h, hz)) {
            next.custom = true;
        }
        pane.monitorEdited(monitorName, next);
    }

    function bestRefreshFor(w, h, preferredHz) {
        const modes = (currentMonitor && currentMonitor.modes) ? currentMonitor.modes : [];
        let best = -1;
        let bestDiff = 1e9;
        for (let i = 0; i < modes.length; i++) {
            const m = modes[i];
            if (m.width === w && m.height === h) {
                const d = Math.abs(m.refresh - preferredHz);
                if (d < bestDiff) { bestDiff = d; best = m.refresh; }
            }
        }
        return best > 0 ? best : preferredHz;
    }

    function selectAspect(aspect) {
        aspectFilter = aspect;
        if (!aspect || !currentMonitor || !currentMonitor.modes) return;
        if (effectiveAspect === aspect) return;
        // Pick the highest-resolution, highest-refresh mode matching this aspect ratio
        for (let i = 0; i < currentMonitor.modes.length; i++) {
            const m = currentMonitor.modes[i];
            if (m.aspect === aspect) {
                commitPatch({ width: m.width, height: m.height, refresh: m.refresh });
                return;
            }
        }
    }

    function selectResolution(w, h) {
        const hz = bestRefreshFor(w, h, effectiveCfg.refresh);
        commitPatch({ width: w, height: h, refresh: hz });
    }

    Column {
        id: col
        width: pane.width - (displayVBar.size < 1.0 ? pane.s(12) : 0)
        spacing: pane.s(7)

        // ---- Active monitor summary card (surface0 on popup base, no border) ----
        Rectangle {
            visible: pane.currentMonitor !== null
            width: parent.width
            height: summaryRow.implicitHeight + pane.s(22)
            radius: pane.theme ? pane.theme.borderRadius : pane.s(12)
            color: summaryCardGlass.active ? "transparent" : (pane.theme ? Qt.alpha(pane.isPending ? pane.theme.surface1 : pane.theme.surface0, pane.elementOpacity) : "transparent")

            GlassFill {
                id: summaryCardGlass
                z: -1
                anchors.fill: parent
                radius: parent.radius
                tintColor: pane.theme ? (pane.isPending ? pane.theme.surface1 : pane.theme.surface0) : "#313244"
                tintAmount: 0.25
            }

            RowLayout {
                id: summaryRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: pane.s(14)
                anchors.rightMargin: pane.s(14)
                spacing: pane.s(10)

                PluginIcon {
                    text: "󰍹"
                    color: pane.isPending ? pane.pendingColor : pane.accent
                    font.pixelSize: pane.s(20)
                }

                Column {
                    Layout.fillWidth: true
                    spacing: pane.s(2)

                    Row {
                        spacing: pane.s(7)
                        PluginText {
                            textFormat: Text.PlainText
                            text: pane.monitorName
                            font.pixelSize: pane.s(14)
                            font.bold: true
                        }
                        Rectangle {
                            visible: pane.showDot
                            width: pane.s(7)
                            height: width
                            radius: width / 2
                            anchors.verticalCenter: parent.verticalCenter
                            color: pane.isPending ? pane.pendingColor : pane.accent
                        }
                    }

                    PluginText {
                        textFormat: Text.PlainText
                        text: pane.effectiveCfg.width + " × " + pane.effectiveCfg.height
                            + " @ " + pane.formatHz(pane.effectiveCfg.refresh)
                            + (pane.effectiveAspect ? ("  ·  " + pane.effectiveAspect) : "")
                            + "  ·  " + pane.formatScale(pane.scaleDragging ? pane.scaleDragVal : pane.effectiveCfg.scale)
                        color: pane.isPending
                            ? pane.pendingColor
                            : (pane.theme ? pane.theme.subtext0 : "transparent")
                        font.pixelSize: pane.s(11.5)
                        font.bold: pane.isPending
                    }
                }

                PluginButton {
                    visible: pane.isSaved || pane.isPending
                    implicitHeight: Math.round(pane.s(30))
                    text: pane.tr("mon_reset")
                    accentColor: pane.theme ? (pane.isPending ? pane.theme.surface2 : pane.theme.surface1) : "transparent"
                    textColor: pane.theme ? pane.theme.text : "transparent"
                    onClicked: {
                        if (pane.monitorName) pane.monitorCleared(pane.monitorName);
                    }
                }
            }
        }

        // ---- Monitor selector (only shown when multiple monitors exist) ----
        SettingsRow {
            visible: pane.monitors.length > 1
            width: parent.width
            searchable: false
            stackBelowWidth: 0
            title: pane.tr("mon_output")
            baseColor: pane.theme ? pane.surf(pane.theme.surface0) : "transparent"
            hoverColor: pane.theme ? pane.theme.surface1 : "transparent"
            borderWidth: 0
            borderColor: "transparent"
            verticalPadding: pane.s(10)
            horizontalPadding: pane.s(14)

            PluginDropdown {
                plugin: pane.plugin
                implicitWidth: Math.round(pane.s(220))
                options: pane.monitorLabels
                currentIndex: pane.selectedIndex
                baseColor: pane.theme ? pane.theme.surface1 : "transparent"
                hoverColor: pane.theme ? pane.theme.surface2 : "transparent"
                dropdownColor: pane.theme ? pane.theme.surface0 : "transparent"
                borderColor: "transparent"
                onSelected: idx => {
                    if (idx >= 0 && idx < pane.monitors.length) pane.selectedIndex = idx;
                }
            }
        }

        // ---- Section heading: Display mode ----
        Item {
            width: parent.width
            height: pane.s(26)
            PluginText {
                x: pane.s(4)
                anchors.bottom: parent.bottom
                anchors.bottomMargin: pane.s(3)
                text: pane.tr("sec_mon_mode")
                color: pane.theme ? pane.theme.subtext0 : "transparent"
                font.pixelSize: pane.s(12)
                font.bold: true
            }
        }

        // ---- Aspect ratio ----
        SettingsRow {
            width: parent.width
            searchable: false
            stackBelowWidth: 0
            title: pane.tr("mon_aspect")
            description: pane.tr("mon_aspect_desc")
            baseColor: pane.theme ? pane.surf(pane.theme.surface0) : "transparent"
            hoverColor: pane.theme ? pane.theme.surface1 : "transparent"
            borderWidth: 0
            borderColor: "transparent"
            verticalPadding: pane.s(10)
            horizontalPadding: pane.s(14)

            PluginDropdown {
                plugin: pane.plugin
                implicitWidth: Math.round(pane.s(190))
                options: pane.aspectLabels
                currentIndex: pane.aspectIndex
                baseColor: pane.theme ? pane.theme.surface1 : "transparent"
                hoverColor: pane.theme ? pane.theme.surface2 : "transparent"
                dropdownColor: pane.theme ? pane.theme.surface0 : "transparent"
                borderColor: "transparent"
                onSelected: idx => {
                    if (idx >= 0 && idx < pane.aspectValues.length) {
                        pane.selectAspect(pane.aspectValues[idx]);
                    }
                }
            }
        }

        // ---- Resolution ----
        SettingsRow {
            width: parent.width
            searchable: false
            stackBelowWidth: 0
            title: pane.tr("mon_resolution")
            baseColor: pane.theme ? pane.surf(pane.isPending ? pane.theme.surface1 : pane.theme.surface0) : "transparent"
            hoverColor: pane.theme ? (pane.isPending ? pane.theme.surface2 : pane.theme.surface1) : "transparent"
            borderWidth: 0
            borderColor: "transparent"
            verticalPadding: pane.s(10)
            horizontalPadding: pane.s(14)

            PluginDropdown {
                plugin: pane.plugin
                implicitWidth: Math.round(pane.s(210))
                options: pane.resolutionLabels
                currentIndex: pane.resolutionIndex
                baseColor: pane.theme ? (pane.isPending ? pane.theme.surface2 : pane.theme.surface1) : "transparent"
                hoverColor: pane.theme ? pane.theme.surface2 : "transparent"
                dropdownColor: pane.theme ? pane.theme.surface0 : "transparent"
                borderColor: "transparent"
                onSelected: idx => {
                    if (idx >= 0 && idx < pane.resolutionList.length) {
                        const r = pane.resolutionList[idx];
                        pane.selectResolution(r.width, r.height);
                    }
                }
            }
        }

        // ---- Refresh rate ----
        SettingsRow {
            width: parent.width
            searchable: false
            stackBelowWidth: 0
            title: pane.tr("mon_refresh")
            baseColor: pane.theme ? pane.surf(pane.isPending ? pane.theme.surface1 : pane.theme.surface0) : "transparent"
            hoverColor: pane.theme ? (pane.isPending ? pane.theme.surface2 : pane.theme.surface1) : "transparent"
            borderWidth: 0
            borderColor: "transparent"
            verticalPadding: pane.s(10)
            horizontalPadding: pane.s(14)

            PluginDropdown {
                plugin: pane.plugin
                implicitWidth: Math.round(pane.s(190))
                options: pane.refreshLabels
                currentIndex: pane.refreshIndex
                baseColor: pane.theme ? (pane.isPending ? pane.theme.surface2 : pane.theme.surface1) : "transparent"
                hoverColor: pane.theme ? pane.theme.surface2 : "transparent"
                dropdownColor: pane.theme ? pane.theme.surface0 : "transparent"
                borderColor: "transparent"
                onSelected: idx => {
                    if (idx >= 0 && idx < pane.refreshList.length) {
                        pane.commitPatch({ refresh: pane.refreshList[idx] });
                    }
                }
            }
        }

        // ---- Section heading: Scale & orientation ----
        Item {
            width: parent.width
            height: pane.s(26)
            PluginText {
                x: pane.s(4)
                anchors.bottom: parent.bottom
                anchors.bottomMargin: pane.s(3)
                text: pane.tr("sec_mon_layout")
                color: pane.theme ? pane.theme.subtext0 : "transparent"
                font.pixelSize: pane.s(12)
                font.bold: true
            }
        }

        // ---- Scale ----
        SettingsRow {
            width: parent.width
            searchable: false
            stackBelowWidth: 0
            title: pane.tr("mon_scale")
            baseColor: pane.theme ? pane.surf(pane.isPending ? pane.theme.surface1 : pane.theme.surface0) : "transparent"
            hoverColor: pane.theme ? (pane.isPending ? pane.theme.surface2 : pane.theme.surface1) : "transparent"
            borderWidth: 0
            borderColor: "transparent"
            verticalPadding: pane.s(10)
            horizontalPadding: pane.s(14)
            bottomSpacing: pane.s(8)

            PluginText {
                textFormat: Text.PlainText
                text: pane.formatScale(pane.scaleDragging ? pane.scaleDragVal : pane.effectiveCfg.scale)
                color: pane.isPending ? pane.pendingColor : (pane.theme ? pane.theme.subtext0 : "transparent")
                font.pixelSize: pane.s(12)
                font.bold: pane.isPending
            }

            bottomContent: [
                PluginSlider {
                    id: scaleSlider
                    property real lastMovedVal: NaN
                    Layout.fillWidth: true
                    plugin: pane.plugin
                    from: 0.5
                    to: 3.0
                    stepSize: 0.05
                    defaultValue: 1.0
                    backgroundColor: pane.theme ? (pane.isPending ? pane.theme.surface2 : pane.theme.surface1) : "transparent"
                    valueFormatter: v => pane.formatScale(v)
                    Binding on value {
                        when: !scaleSlider.isDragging && isNaN(scaleSlider.lastMovedVal)
                        value: Number(pane.effectiveCfg.scale || 1.0)
                    }
                    onIsDraggingChanged: {
                        pane.scaleDragging = isDragging;
                        if (isDragging) pane.scaleDragVal = scaleSlider.dragPreview;
                    }
                    onDragPreviewChanged: if (isDragging) pane.scaleDragVal = dragPreview
                    onMoved: val => {
                        if (isDragging) {
                            scaleSlider.lastMovedVal = val;
                            pane.scaleDragVal = val;
                        } else {
                            scaleSlider.lastMovedVal = NaN;
                            const rounded = Math.round(Math.round(val / 0.05) * 0.05 * 100) / 100;
                            pane.commitPatch({ scale: rounded });
                        }
                    }
                    onDragFinished: {
                        const target = isNaN(scaleSlider.lastMovedVal) ? scaleSlider.value : scaleSlider.lastMovedVal;
                        scaleSlider.lastMovedVal = NaN;
                        const rounded = Math.round(Math.round(target / 0.05) * 0.05 * 100) / 100;
                        pane.commitPatch({ scale: rounded });
                    }
                }
            ]
        }

        // ---- Rotation ----
        SettingsRow {
            width: parent.width
            searchable: false
            stackBelowWidth: 0
            title: pane.tr("mon_rotation")
            baseColor: pane.theme ? pane.surf(pane.isPending ? pane.theme.surface1 : pane.theme.surface0) : "transparent"
            hoverColor: pane.theme ? (pane.isPending ? pane.theme.surface2 : pane.theme.surface1) : "transparent"
            borderWidth: 0
            borderColor: "transparent"
            verticalPadding: pane.s(10)
            horizontalPadding: pane.s(14)

            PluginDropdown {
                plugin: pane.plugin
                implicitWidth: Math.round(pane.s(150))
                options: pane.rotationLabels
                currentIndex: pane.effectiveRotation
                baseColor: pane.theme ? (pane.isPending ? pane.theme.surface2 : pane.theme.surface1) : "transparent"
                hoverColor: pane.theme ? pane.theme.surface2 : "transparent"
                dropdownColor: pane.theme ? pane.theme.surface0 : "transparent"
                borderColor: "transparent"
                onSelected: idx => {
                    if (idx >= 0 && idx <= 3) pane.commitPatch({ transform: idx + (pane.effectiveFlipped ? 4 : 0) });
                }
            }
        }

        // ---- Flip horizontally ----
        SettingsRow {
            width: parent.width
            searchable: false
            stackBelowWidth: 0
            title: pane.tr("mon_flip")
            baseColor: pane.theme ? pane.surf(pane.isPending ? pane.theme.surface1 : pane.theme.surface0) : "transparent"
            hoverColor: pane.theme ? (pane.isPending ? pane.theme.surface2 : pane.theme.surface1) : "transparent"
            borderWidth: 0
            borderColor: "transparent"
            verticalPadding: pane.s(10)
            horizontalPadding: pane.s(14)

            PluginSwitch {
                plugin: pane.plugin
                checked: pane.effectiveFlipped
                baseColor: pane.theme ? (pane.isPending ? pane.theme.surface2 : pane.theme.surface1) : "transparent"
                onToggled: val => pane.commitPatch({ transform: pane.effectiveRotation + (val ? 4 : 0) })
            }
        }

        // ---- Section heading: Custom mode ----
        Item {
            width: parent.width
            height: pane.s(26)
            PluginText {
                x: pane.s(4)
                anchors.bottom: parent.bottom
                anchors.bottomMargin: pane.s(3)
                text: pane.tr("sec_mon_custom")
                color: pane.theme ? pane.theme.subtext0 : "transparent"
                font.pixelSize: pane.s(12)
                font.bold: true
            }
        }

        SettingsRow {
            width: parent.width
            searchable: false
            stackBelowWidth: 0
            title: pane.tr("mon_custom_toggle")
            description: pane.tr("mon_custom_desc")
            baseColor: pane.theme ? pane.surf(pane.theme.surface0) : "transparent"
            hoverColor: pane.theme ? pane.theme.surface1 : "transparent"
            borderWidth: 0
            borderColor: "transparent"
            verticalPadding: pane.s(10)
            horizontalPadding: pane.s(14)

            PluginSwitch {
                plugin: pane.plugin
                checked: pane.customMode
                baseColor: pane.theme ? pane.theme.surface1 : "transparent"
                onToggled: val => pane.customMode = val
            }
        }

        SettingsRow {
            visible: pane.customMode
            width: parent.width
            searchable: false
            stackBelowWidth: 0
            title: pane.tr("mon_width")
            baseColor: pane.theme ? pane.surf(pane.theme.surface0) : "transparent"
            hoverColor: pane.theme ? pane.theme.surface1 : "transparent"
            borderWidth: 0
            borderColor: "transparent"
            verticalPadding: pane.s(10)
            horizontalPadding: pane.s(14)

            PluginNumber {
                id: customWidthNum
                plugin: pane.plugin
                from: 320
                to: 7680
                stepSize: 16
                decimals: 0
                suffix: " px"
                baseColor: pane.theme ? pane.theme.surface1 : "transparent"
                buttonColor: pane.theme ? pane.theme.surface2 : "transparent"
                borderColor: "transparent"
                Binding on value {
                    when: !customWidthNum.isEditing
                    value: pane.effectiveCfg.width
                }
                onIsEditingChanged: pane.hasInputFocus = customWidthNum.isEditing || customHeightNum.isEditing || customHzNum.isEditing
                onTriggered: pane.commitPatch({ width: Math.round(value) })
            }
        }

        SettingsRow {
            visible: pane.customMode
            width: parent.width
            searchable: false
            stackBelowWidth: 0
            title: pane.tr("mon_height")
            baseColor: pane.theme ? pane.surf(pane.theme.surface0) : "transparent"
            hoverColor: pane.theme ? pane.theme.surface1 : "transparent"
            borderWidth: 0
            borderColor: "transparent"
            verticalPadding: pane.s(10)
            horizontalPadding: pane.s(14)

            PluginNumber {
                id: customHeightNum
                plugin: pane.plugin
                from: 200
                to: 4320
                stepSize: 16
                decimals: 0
                suffix: " px"
                baseColor: pane.theme ? pane.theme.surface1 : "transparent"
                buttonColor: pane.theme ? pane.theme.surface2 : "transparent"
                borderColor: "transparent"
                Binding on value {
                    when: !customHeightNum.isEditing
                    value: pane.effectiveCfg.height
                }
                onIsEditingChanged: pane.hasInputFocus = customWidthNum.isEditing || customHeightNum.isEditing || customHzNum.isEditing
                onTriggered: pane.commitPatch({ height: Math.round(value) })
            }
        }

        SettingsRow {
            visible: pane.customMode
            width: parent.width
            searchable: false
            stackBelowWidth: 0
            title: pane.tr("mon_refresh")
            baseColor: pane.theme ? pane.surf(pane.theme.surface0) : "transparent"
            hoverColor: pane.theme ? pane.theme.surface1 : "transparent"
            borderWidth: 0
            borderColor: "transparent"
            verticalPadding: pane.s(10)
            horizontalPadding: pane.s(14)

            PluginNumber {
                id: customHzNum
                plugin: pane.plugin
                from: 24
                to: 600
                stepSize: 1
                decimals: 3
                suffix: " Hz"
                baseColor: pane.theme ? pane.theme.surface1 : "transparent"
                buttonColor: pane.theme ? pane.theme.surface2 : "transparent"
                borderColor: "transparent"
                Binding on value {
                    when: !customHzNum.isEditing
                    value: pane.effectiveCfg.refresh
                }
                onIsEditingChanged: pane.hasInputFocus = customWidthNum.isEditing || customHeightNum.isEditing || customHzNum.isEditing
                onTriggered: pane.commitPatch({ refresh: Math.round(value * 1000) / 1000 })
            }
        }
    }
}
