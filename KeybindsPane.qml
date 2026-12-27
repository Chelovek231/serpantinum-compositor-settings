import QtQuick
import qs.sdk

// Interactive keybindings editor + live active binds viewer
Column {
    id: pane

    property var plugin: null
    property var binds: []
    property var bindActions: []
    property var existingBinds: []
    property string searchQuery: ""
    property bool pending: false
    signal bindsEdited(var nextBinds)

    function s(v) { return plugin ? plugin.s(v) : v; }
    function tr(k) { return plugin ? plugin.t(k, k) : k; }
    readonly property var theme: plugin ? plugin.theme : null
    readonly property color accent: theme ? theme.mauve : "transparent"
    readonly property color pendingColor: theme ? theme.peach : "transparent"

    property var editMods: ["SUPER"]
    property string editKey: ""
    property string editAction: "exec"
    property string editArg: ""
    property bool editRepeat: false
    property bool editLocked: false
    property int editIndex: -1
    property bool recording: false
    property string formError: ""

    spacing: s(10)

    readonly property var allMods: ["SUPER", "CTRL", "ALT", "SHIFT"]
    readonly property bool needsCmd: editAction === "exec"
    readonly property bool needsWs: editAction === "ws_switch" || editAction === "ws_move"

    function toggleMod(m) {
        const idx = editMods.indexOf(m);
        const next = editMods.slice();
        if (idx >= 0) next.splice(idx, 1);
        else next.push(m);
        editMods = allMods.filter(x => next.indexOf(x) >= 0);
    }

    function resetForm() {
        editMods = ["SUPER"];
        editKey = "";
        editAction = bindActions.length ? bindActions[0] : "exec";
        editArg = "";
        editRepeat = false;
        editLocked = false;
        editIndex = -1;
        recording = false;
        formError = "";
    }

    function startEdit(idx) {
        const b = binds[idx];
        if (!b) return;
        editMods = (b.mods || []).slice();
        editKey = b.key || "";
        editAction = b.action || "exec";
        editArg = b.arg || "";
        editRepeat = !!b.repeat;
        editLocked = !!b.locked;
        editIndex = idx;
        recording = false;
        formError = "";
    }

    function saveForm() {
        const k = editKey.trim();
        if (!/^[A-Za-z0-9_:\-]{1,40}$/.test(k)) {
            formError = tr("bind_err_key");
            return;
        }
        const a = editArg.trim();
        if (needsCmd && !a) {
            formError = tr("bind_err_cmd");
            return;
        }
        if (needsWs && (!/^\d{1,2}$/.test(a) || Number(a) < 1 || Number(a) > 20)) {
            formError = tr("bind_err_ws");
            return;
        }
        formError = "";
        const entry = {
            mods: allMods.filter(x => editMods.indexOf(x) >= 0),
            key: k,
            action: editAction,
            arg: (needsCmd || needsWs) ? a : "",
            repeat: editRepeat,
            locked: editLocked
        };
        const next = binds.slice();
        if (editIndex >= 0 && editIndex < next.length) next[editIndex] = entry;
        else next.push(entry);
        pane.bindsEdited(next);
        resetForm();
    }

    function removeBind(idx) {
        const next = binds.slice();
        next.splice(idx, 1);
        if (editIndex === idx) resetForm();
        else if (editIndex > idx) editIndex--;
        pane.bindsEdited(next);
    }

    function formatCombo(b) {
        const parts = (b.mods || []).slice();
        if (b.key) parts.push(b.key);
        return parts.join(" + ");
    }

    function mapQtKey(event) {
        const k = event.key;
        if (k === Qt.Key_Control || k === Qt.Key_Shift || k === Qt.Key_Alt || k === Qt.Key_Meta || k === Qt.Key_Super_L || k === Qt.Key_Super_R) return "";
        const special = {};
        special[Qt.Key_Return] = "Return";
        special[Qt.Key_Enter] = "Return";
        special[Qt.Key_Space] = "Space";
        special[Qt.Key_Tab] = "Tab";
        special[Qt.Key_Escape] = "Escape";
        special[Qt.Key_Backspace] = "BackSpace";
        special[Qt.Key_Delete] = "Delete";
        special[Qt.Key_Insert] = "Insert";
        special[Qt.Key_Home] = "Home";
        special[Qt.Key_End] = "End";
        special[Qt.Key_PageUp] = "Prior";
        special[Qt.Key_PageDown] = "Next";
        special[Qt.Key_Left] = "Left";
        special[Qt.Key_Right] = "Right";
        special[Qt.Key_Up] = "Up";
        special[Qt.Key_Down] = "Down";
        special[Qt.Key_Print] = "Print";
        special[Qt.Key_Minus] = "minus";
        special[Qt.Key_Equal] = "equal";
        special[Qt.Key_Comma] = "comma";
        special[Qt.Key_Period] = "period";
        special[Qt.Key_Slash] = "slash";
        special[Qt.Key_Semicolon] = "semicolon";
        special[Qt.Key_BracketLeft] = "bracketleft";
        special[Qt.Key_BracketRight] = "bracketright";
        special[Qt.Key_VolumeUp] = "XF86AudioRaiseVolume";
        special[Qt.Key_VolumeDown] = "XF86AudioLowerVolume";
        special[Qt.Key_VolumeMute] = "XF86AudioMute";
        special[Qt.Key_MediaPlay] = "XF86AudioPlay";
        special[Qt.Key_MediaNext] = "XF86AudioNext";
        special[Qt.Key_MediaPrevious] = "XF86AudioPrev";
        if (special[k]) return special[k];
        if (k >= Qt.Key_F1 && k <= Qt.Key_F12) return "F" + (k - Qt.Key_F1 + 1);
        if (k >= Qt.Key_A && k <= Qt.Key_Z) return String.fromCharCode(65 + (k - Qt.Key_A));
        if (k >= Qt.Key_0 && k <= Qt.Key_9) return String.fromCharCode(48 + (k - Qt.Key_0));
        return "";
    }

    // Hidden key capture target while recording
    Item {
        id: keyCatcher
        width: 0
        height: 0
        focus: pane.recording
        Keys.onPressed: event => {
            if (!pane.recording) return;
            const name = pane.mapQtKey(event);
            if (!name) return;
            const mods = [];
            if (event.modifiers & Qt.MetaModifier) mods.push("SUPER");
            if (event.modifiers & Qt.ControlModifier) mods.push("CTRL");
            if (event.modifiers & Qt.AltModifier) mods.push("ALT");
            if (event.modifiers & Qt.ShiftModifier) mods.push("SHIFT");
            if (mods.length > 0) pane.editMods = mods;
            pane.editKey = name;
            pane.recording = false;
            pane.formError = "";
            event.accepted = true;
        }
    }

    // ---- Editor Card ----
    Rectangle {
        width: pane.width
        height: editorCol.implicitHeight + pane.s(24)
        radius: pane.s(12)
        color: pane.theme ? pane.theme.surface0 : "transparent"

        Column {
            id: editorCol
            x: pane.s(14)
            y: pane.s(12)
            width: parent.width - pane.s(28)
            spacing: pane.s(10)

            PluginText {
                text: pane.tr(pane.editIndex >= 0 ? "bind_edit_title" : "bind_add_title")
                color: pane.accent
                font.pixelSize: pane.s(11.5)
                font.bold: true
            }

            // Modifiers + Key input + Record button
            Flow {
                width: parent.width
                spacing: pane.s(6)

                Repeater {
                    model: pane.allMods
                    Rectangle {
                        required property string modelData
                        readonly property bool active: pane.editMods.indexOf(modelData) >= 0
                        width: modLbl.implicitWidth + pane.s(16)
                        height: pane.s(30)
                        radius: pane.s(8)
                        color: active ? pane.accent : (pane.theme ? pane.theme.crust : "transparent")
                        Behavior on color { ColorAnimation { duration: 150 } }
                        PluginText {
                            id: modLbl
                            anchors.centerIn: parent
                            text: modelData
                            color: active
                                ? (pane.theme ? pane.theme.crust : "transparent")
                                : (pane.theme ? pane.theme.text : "transparent")
                            font.pixelSize: pane.s(11)
                            font.bold: active
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: pane.toggleMod(modelData)
                        }
                    }
                }

                // Key name input
                Rectangle {
                    width: pane.s(130)
                    height: pane.s(30)
                    radius: pane.s(8)
                    color: pane.theme ? pane.theme.crust : "transparent"
                    border.width: keyInput.activeFocus ? 1 : 0
                    border.color: keyInput.activeFocus ? pane.accent : "transparent"

                    TextInput {
                        id: keyInput
                        anchors.fill: parent
                        anchors.margins: pane.s(7)
                        verticalAlignment: TextInput.AlignVCenter
                        clip: true
                        color: pane.theme ? pane.theme.text : "transparent"
                        font.family: pane.theme ? pane.theme.fontFamily : ""
                        font.pixelSize: pane.s(12)
                        selectByMouse: true
                        validator: RegularExpressionValidator { regularExpression: /[A-Za-z0-9_:\-]{0,40}/ }
                        text: pane.editKey
                        onTextEdited: { pane.editKey = text; pane.formError = ""; }
                    }
                    PluginText {
                        x: pane.s(8)
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !keyInput.text && !keyInput.activeFocus
                        text: pane.tr("bind_key_placeholder")
                        color: pane.theme ? pane.theme.subtext0 : "transparent"
                        font.pixelSize: pane.s(11)
                    }
                }

                // Record shortcut button
                Rectangle {
                    width: recLbl.implicitWidth + pane.s(18)
                    height: pane.s(30)
                    radius: pane.s(8)
                    color: pane.recording
                        ? pane.pendingColor
                        : (pane.theme ? pane.theme.surface1 : "transparent")
                    Behavior on color { ColorAnimation { duration: 160 } }
                    PluginText {
                        id: recLbl
                        anchors.centerIn: parent
                        text: pane.tr(pane.recording ? "bind_recording" : "bind_record")
                        color: pane.recording
                            ? (pane.theme ? pane.theme.crust : "transparent")
                            : (pane.theme ? pane.theme.text : "transparent")
                        font.pixelSize: pane.s(11)
                        font.bold: pane.recording
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            pane.recording = !pane.recording;
                            if (pane.recording) keyCatcher.forceActiveFocus();
                        }
                    }
                }
            }

            // Action picker
            Flow {
                width: parent.width
                spacing: pane.s(4)
                Repeater {
                    model: pane.bindActions
                    Rectangle {
                        required property string modelData
                        readonly property bool selected: pane.editAction === modelData
                        width: actLbl.implicitWidth + pane.s(14)
                        height: pane.s(26)
                        radius: pane.s(7)
                        color: selected
                            ? pane.accent
                            : (actArea.containsMouse
                                ? (pane.theme ? pane.theme.surface2 : "transparent")
                                : (pane.theme ? pane.theme.crust : "transparent"))
                        Behavior on color { ColorAnimation { duration: 150 } }
                        PluginText {
                            id: actLbl
                            anchors.centerIn: parent
                            text: pane.tr("bact_" + modelData)
                            color: selected
                                ? (pane.theme ? pane.theme.crust : "transparent")
                                : (pane.theme ? pane.theme.text : "transparent")
                            font.pixelSize: pane.s(11)
                            font.bold: selected
                        }
                        MouseArea {
                            id: actArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { pane.editAction = modelData; pane.formError = ""; }
                        }
                    }
                }
            }

            // Command or Workspace argument field
            Rectangle {
                visible: pane.needsCmd || pane.needsWs
                width: parent.width
                height: pane.s(32)
                radius: pane.s(8)
                color: pane.theme ? pane.theme.crust : "transparent"
                border.width: argInput.activeFocus ? 1 : 0
                border.color: argInput.activeFocus ? pane.accent : "transparent"

                TextInput {
                    id: argInput
                    anchors.fill: parent
                    anchors.margins: pane.s(8)
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    color: pane.theme ? pane.theme.text : "transparent"
                    font.family: pane.theme ? pane.theme.fontFamily : ""
                    font.pixelSize: pane.s(12)
                    selectByMouse: true
                    text: pane.editArg
                    onTextEdited: { pane.editArg = text; pane.formError = ""; }
                    onAccepted: pane.saveForm()
                }
                PluginText {
                    x: pane.s(8)
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !argInput.text && !argInput.activeFocus
                    text: pane.tr(pane.needsWs ? "bind_ws_placeholder" : "bind_cmd_placeholder")
                    color: pane.theme ? pane.theme.subtext0 : "transparent"
                    font.pixelSize: pane.s(11.5)
                }
            }

            // Flags + Add/Update button row
            Item {
                width: parent.width
                height: pane.s(30)

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: pane.s(6)

                    Rectangle {
                        width: repLbl.implicitWidth + pane.s(16)
                        height: pane.s(26)
                        radius: pane.s(7)
                        color: pane.editRepeat ? pane.accent : (pane.theme ? pane.theme.crust : "transparent")
                        PluginText {
                            id: repLbl
                            anchors.centerIn: parent
                            text: pane.tr("bind_flag_repeat")
                            color: pane.editRepeat
                                ? (pane.theme ? pane.theme.crust : "transparent")
                                : (pane.theme ? pane.theme.subtext0 : "transparent")
                            font.pixelSize: pane.s(11)
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: pane.editRepeat = !pane.editRepeat
                        }
                    }

                    Rectangle {
                        width: lockLbl.implicitWidth + pane.s(16)
                        height: pane.s(26)
                        radius: pane.s(7)
                        color: pane.editLocked ? pane.accent : (pane.theme ? pane.theme.crust : "transparent")
                        PluginText {
                            id: lockLbl
                            anchors.centerIn: parent
                            text: pane.tr("bind_flag_locked")
                            color: pane.editLocked
                                ? (pane.theme ? pane.theme.crust : "transparent")
                                : (pane.theme ? pane.theme.subtext0 : "transparent")
                            font.pixelSize: pane.s(11)
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: pane.editLocked = !pane.editLocked
                        }
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: pane.s(6)

                    Rectangle {
                        visible: pane.editIndex >= 0
                        width: cancelEditLbl.implicitWidth + pane.s(18)
                        height: pane.s(28)
                        radius: pane.s(8)
                        color: pane.theme ? pane.theme.surface1 : "transparent"
                        PluginText {
                            id: cancelEditLbl
                            anchors.centerIn: parent
                            text: pane.tr("discard")
                            font.pixelSize: pane.s(11.5)
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: pane.resetForm()
                        }
                    }

                    Rectangle {
                        width: addLbl.implicitWidth + pane.s(22)
                        height: pane.s(28)
                        radius: pane.s(8)
                        color: pane.accent
                        PluginText {
                            id: addLbl
                            anchors.centerIn: parent
                            text: pane.tr(pane.editIndex >= 0 ? "bind_save_btn" : "bind_add_btn")
                            color: pane.theme ? pane.theme.crust : "transparent"
                            font.pixelSize: pane.s(11.5)
                            font.bold: true
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: pane.saveForm()
                        }
                    }
                }
            }

            PluginText {
                visible: pane.formError.length > 0
                textFormat: Text.PlainText
                text: pane.formError
                color: pane.theme ? pane.theme.red : "transparent"
                font.pixelSize: pane.s(11)
            }
        }
    }

    // ---- Custom Plugin Binds Section ----
    Item {
        width: pane.width
        height: pane.s(24)
        PluginText {
            id: customHdr
            x: pane.s(4)
            anchors.bottom: parent.bottom
            anchors.bottomMargin: pane.s(4)
            text: pane.tr("sec_plugin_binds") + " (" + pane.binds.length + ")"
            color: pane.pending ? pane.pendingColor : pane.accent
            font.pixelSize: pane.s(11)
            font.bold: true
        }
        Rectangle {
            x: customHdr.x + customHdr.implicitWidth + pane.s(10)
            width: Math.max(0, parent.width - x - pane.s(4))
            height: 1
            anchors.verticalCenter: customHdr.verticalCenter
            color: pane.theme ? Qt.alpha(pane.theme.surface2, 0.55) : "transparent"
        }
    }

    PluginText {
        visible: pane.binds.length === 0
        x: pane.s(8)
        text: pane.tr("bind_empty")
        color: pane.theme ? pane.theme.subtext0 : "transparent"
        font.pixelSize: pane.s(12)
    }

    Repeater {
        model: pane.binds
        Rectangle {
            id: bindCard
            required property var modelData
            required property int index
            readonly property string comboText: pane.formatCombo(modelData)
            readonly property string detailText: pane.tr("bact_" + modelData.action) + (modelData.arg ? ": " + modelData.arg : "")
            readonly property bool matchesSearch: {
                const q = pane.searchQuery.trim().toLowerCase();
                if (!q) return true;
                return comboText.toLowerCase().indexOf(q) >= 0 || detailText.toLowerCase().indexOf(q) >= 0;
            }

            visible: matchesSearch
            width: pane.width
            height: matchesSearch ? pane.s(46) : 0
            radius: pane.s(11)
            color: pane.theme ? (bHover.hovered ? pane.theme.surface1 : pane.theme.surface0) : "transparent"
            border.width: pane.editIndex === index ? 1 : 0
            border.color: pane.editIndex === index ? pane.accent : "transparent"
            Behavior on color { ColorAnimation { duration: 160 } }
            HoverHandler { id: bHover }

            Rectangle {
                id: comboBadge
                x: pane.s(12)
                anchors.verticalCenter: parent.verticalCenter
                width: comboLbl.implicitWidth + pane.s(16)
                height: pane.s(26)
                radius: pane.s(7)
                color: pane.theme ? pane.theme.crust : "transparent"
                PluginText {
                    id: comboLbl
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: bindCard.comboText
                    color: pane.accent
                    font.pixelSize: pane.s(11)
                    font.bold: true
                }
            }

            PluginText {
                x: comboBadge.x + comboBadge.width + pane.s(10)
                width: Math.max(0, parent.width - x - pane.s(74))
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: bindCard.detailText
                font.pixelSize: pane.s(12)
            }

            Row {
                anchors.right: parent.right
                anchors.rightMargin: pane.s(10)
                anchors.verticalCenter: parent.verticalCenter
                spacing: pane.s(4)

                Rectangle {
                    width: pane.s(26)
                    height: pane.s(26)
                    radius: pane.s(7)
                    color: pane.theme ? pane.theme.crust : "transparent"
                    PluginIcon {
                        anchors.centerIn: parent
                        text: "󰏫"
                        font.pixelSize: pane.s(12)
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: pane.startEdit(bindCard.index)
                    }
                }

                Rectangle {
                    width: pane.s(26)
                    height: pane.s(26)
                    radius: pane.s(7)
                    color: pane.theme ? pane.theme.crust : "transparent"
                    PluginText {
                        anchors.centerIn: parent
                        text: "×"
                        color: pane.theme ? pane.theme.red : "transparent"
                        font.pixelSize: pane.s(14)
                        font.bold: true
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: pane.removeBind(bindCard.index)
                    }
                }
            }
        }
    }

    // ---- Existing Active Config Binds (read-only reference) ----
    Item {
        visible: pane.existingBinds.length > 0
        width: pane.width
        height: pane.s(28)
        PluginText {
            id: existHdr
            x: pane.s(4)
            anchors.bottom: parent.bottom
            anchors.bottomMargin: pane.s(4)
            text: pane.tr("sec_existing_binds") + " (" + pane.existingBinds.length + ")"
            color: pane.theme ? pane.theme.subtext0 : "transparent"
            font.pixelSize: pane.s(11)
            font.bold: true
        }
        Rectangle {
            x: existHdr.x + existHdr.implicitWidth + pane.s(10)
            width: Math.max(0, parent.width - x - pane.s(4))
            height: 1
            anchors.verticalCenter: existHdr.verticalCenter
            color: pane.theme ? Qt.alpha(pane.theme.surface2, 0.4) : "transparent"
        }
    }

    Repeater {
        model: pane.existingBinds
        Rectangle {
            id: exCard
            required property var modelData
            readonly property string info: modelData.detail ? (modelData.action + " · " + modelData.detail) : modelData.action
            readonly property bool matchesSearch: {
                const q = pane.searchQuery.trim().toLowerCase();
                if (!q) return true;
                return (modelData.combo || "").toLowerCase().indexOf(q) >= 0 || info.toLowerCase().indexOf(q) >= 0;
            }

            visible: matchesSearch
            width: pane.width
            height: matchesSearch ? pane.s(38) : 0
            radius: pane.s(9)
            color: pane.theme ? Qt.alpha(pane.theme.surface0, 0.55) : "transparent"

            Rectangle {
                id: exBadge
                x: pane.s(10)
                anchors.verticalCenter: parent.verticalCenter
                width: exComboLbl.implicitWidth + pane.s(14)
                height: pane.s(22)
                radius: pane.s(6)
                color: pane.theme ? pane.theme.crust : "transparent"
                PluginText {
                    id: exComboLbl
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: exCard.modelData.combo || ""
                    color: pane.theme ? pane.theme.subtext1 : "transparent"
                    font.pixelSize: pane.s(10.5)
                }
            }

            PluginText {
                x: exBadge.x + exBadge.width + pane.s(10)
                width: Math.max(0, parent.width - x - pane.s(12))
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: exCard.info
                color: pane.theme ? pane.theme.subtext0 : "transparent"
                font.pixelSize: pane.s(11.5)
            }
        }
    }
}
