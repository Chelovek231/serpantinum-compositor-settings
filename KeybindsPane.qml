import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.sdk
import qs.reusables

// Virtualized keybindings tab: editor + custom binds header, active config binds virtualized in ListView
ListView {
    id: pane

    property var plugin: null
    property var binds: []
    property var bindActions: []
    property bool canUnbind: true
    property bool canReplaceBind: true
    property var existingBinds: []
    property string searchQuery: ""
    property bool pending: false
    signal bindsEdited(var nextBinds)

    function s(v) { return plugin ? plugin.s(v) : v; }
    function tr(k) { return plugin ? plugin.t(k, k) : k; }
    readonly property var theme: plugin ? plugin.theme : null
    readonly property real elementOpacity: (theme && theme.elementOpacity !== undefined) ? theme.elementOpacity : 1.0
    readonly property bool liquidGlass: theme ? Boolean(theme.liquidGlass) : false
    function surf(c) { return liquidGlass ? c : Qt.alpha(c, elementOpacity); }
    readonly property color accent: theme ? theme.mauve : "transparent"
    readonly property color pendingColor: theme ? theme.peach : "transparent"
    property bool hasInputFocus: false

    property var editMods: ["SUPER"]
    property string editKey: ""
    property string editAction: "exec"
    property string editArg: ""
    property int editWs: 1
    property bool editRepeat: false
    property bool editLocked: false
    property int editIndex: -1
    property var editReplaces: null
    property string editExistingCombo: ""
    property bool recording: false
    property string formError: ""
    readonly property bool isEditingBind: editIndex >= 0 || editReplaces !== null
    readonly property bool comboLocked: !canUnbind && editReplaces !== null

    spacing: s(6)
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    cacheBuffer: s(180)
    keyNavigationEnabled: false
    highlightFollowsCurrentItem: false
    readonly property real contentW: pane.width - (bindsVBar.size < 1.0 ? pane.s(12) : 0)

    ScrollBar.vertical: StyledScrollBar {
        id: bindsVBar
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

    readonly property var allMods: ["SUPER", "CTRL", "ALT", "SHIFT"]
    readonly property bool needsCmd: editAction === "exec"
    readonly property bool needsWs: editAction === "ws_switch" || editAction === "ws_move"
    readonly property var actionLabels: bindActions.map(a => tr("bact_" + a))
    readonly property int actionIndex: Math.max(0, bindActions.indexOf(editAction))

    readonly property var filteredExisting: {
        const q = searchQuery.trim().toLowerCase();
        if (!q) return existingBinds;
        return existingBinds.filter(b => {
            const combo = String(b.combo || "").toLowerCase();
            const info = (b.detail ? (b.action + " " + b.detail) : String(b.action || "")).toLowerCase();
            return combo.indexOf(q) >= 0 || info.indexOf(q) >= 0;
        });
    }

    readonly property string currentComboNorm: {
        const k = editKey.trim();
        if (!k) return "";
        return allMods.filter(m => editMods.indexOf(m) >= 0).concat([k]).join(" + ").toLowerCase();
    }

    readonly property bool conflictsExisting: {
        if (!currentComboNorm || !existingBinds.length) return false;
        for (let i = 0; i < existingBinds.length; i++) {
            if (String(existingBinds[i].combo || "").toLowerCase() === currentComboNorm) return true;
        }
        return false;
    }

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
        editWs = 1;
        editRepeat = false;
        editLocked = false;
        editIndex = -1;
        editReplaces = null;
        editExistingCombo = "";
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
        editWs = (b.action === "ws_switch" || b.action === "ws_move") ? (parseInt(b.arg, 10) || 1) : 1;
        editRepeat = !!b.repeat;
        editLocked = !!b.locked;
        editIndex = idx;
        editReplaces = b.replaces ? { mods: (b.replaces.mods || []).slice(), key: b.replaces.key || "", locked: !!b.replaces.locked } : null;
        editExistingCombo = "";
        recording = false;
        formError = "";
        pane.positionViewAtBeginning();
    }

    function startEditExisting(item) {
        if (!item || !item.editable) return;
        const targetNorm = allMods.filter(m => (item.mods || []).indexOf(m) >= 0).concat([item.key || ""]).join(" + ").toLowerCase();
        // If already overridden in plugin binds, edit that entry in place instead of duplicating
        for (let i = 0; i < binds.length; i++) {
            const b = binds[i];
            const bNorm = allMods.filter(m => (b.mods || []).indexOf(m) >= 0).concat([b.key || ""]).join(" + ").toLowerCase();
            if (bNorm === targetNorm) {
                startEdit(i);
                return;
            }
        }
        editMods = (item.mods || []).slice();
        editKey = item.key || "";
        editAction = item.edit_action || (bindActions.length ? bindActions[0] : "exec");
        editArg = item.edit_arg || "";
        editWs = (editAction === "ws_switch" || editAction === "ws_move") ? (parseInt(item.edit_arg, 10) || 1) : 1;
        editRepeat = !!item.repeat;
        editLocked = !!item.locked;
        editIndex = -1;
        editReplaces = { mods: (item.mods || []).slice(), key: item.key || "", locked: !!item.locked };
        editExistingCombo = item.combo || "";
        recording = false;
        formError = "";
        pane.positionViewAtBeginning();
    }

    function saveForm() {
        const k = editKey.trim();
        if (!/^[A-Za-z0-9_:\-]{1,40}$/.test(k)) {
            formError = tr("bind_err_key");
            return;
        }
        let argVal = "";
        if (needsCmd) {
            argVal = editArg.trim();
            if (!argVal) {
                formError = tr("bind_err_cmd");
                return;
            }
        } else if (needsWs) {
            argVal = String(Math.max(1, Math.min(20, Math.round(editWs))));
        }
        formError = "";
        const normMods = allMods.filter(x => editMods.indexOf(x) >= 0);
        const entry = {
            mods: normMods,
            key: k,
            action: editAction,
            arg: argVal,
            repeat: editRepeat,
            locked: editLocked
        };
        if (editReplaces && editReplaces.key) {
            const repMods = allMods.filter(x => (editReplaces.mods || []).indexOf(x) >= 0);
            const changedCombo = repMods.join("+") !== normMods.join("+") || editReplaces.key.toLowerCase() !== k.toLowerCase();
            if (changedCombo || canUnbind) {
                entry.replaces = { mods: repMods, key: editReplaces.key, locked: !!editReplaces.locked };
            }
        }
        const next = binds.slice();
        if (editIndex >= 0 && editIndex < next.length) {
            next[editIndex] = entry;
        } else {
            const newNorm = normMods.concat([k]).join(" + ").toLowerCase();
            let existingIdx = -1;
            for (let i = 0; i < next.length; i++) {
                const b = next[i];
                const bNorm = allMods.filter(m => (b.mods || []).indexOf(m) >= 0).concat([b.key || ""]).join(" + ").toLowerCase();
                if (bNorm === newNorm) { existingIdx = i; break; }
            }
            if (existingIdx >= 0) next[existingIdx] = entry;
            else next.push(entry);
        }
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

    readonly property var cyrillicToKey: ({
        "й": "Q", "ц": "W", "у": "E", "к": "R", "е": "T", "н": "Y", "г": "U", "ш": "I", "щ": "O", "з": "P",
        "х": "bracketleft", "ъ": "bracketright", "ё": "grave",
        "ф": "A", "ы": "S", "в": "D", "а": "F", "п": "G", "р": "H", "о": "J", "л": "K", "д": "L",
        "ж": "semicolon", "э": "apostrophe",
        "я": "Z", "ч": "X", "с": "C", "м": "V", "и": "B", "т": "N", "ь": "M",
        "б": "comma", "ю": "period"
    })

    function mapQtKey(event) {
        const k = event.key;
        if (k === Qt.Key_Control || k === Qt.Key_Shift || k === Qt.Key_Alt || k === Qt.Key_Meta || k === Qt.Key_Super_L || k === Qt.Key_Super_R) return "";
        const special = {};
        special[Qt.Key_Return] = "Return";
        special[Qt.Key_Enter] = "Return";
        special[Qt.Key_Space] = "Space";
        special[Qt.Key_Tab] = "Tab";
        special[Qt.Key_Backtab] = "Tab";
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
        special[Qt.Key_Apostrophe] = "apostrophe";
        special[Qt.Key_QuoteLeft] = "grave";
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
        const ch = (event.text || "").toLowerCase();
        if (ch && cyrillicToKey[ch]) return cyrillicToKey[ch];
        if (k >= 0x0410 && k <= 0x044f) {
            const c = String.fromCharCode(k).toLowerCase();
            if (cyrillicToKey[c]) return cyrillicToKey[c];
        }
        return "";
    }

    header: Column {
        width: pane.contentW
        spacing: pane.s(10)
        bottomPadding: pane.s(6)

        // ---- Editor Card ----
        Rectangle {
            width: parent.width
            height: editorCol.implicitHeight + pane.s(28)
            radius: pane.theme ? pane.theme.borderRadius : pane.s(12)
            color: editorCardGlass.active ? "transparent" : (pane.theme ? Qt.alpha(pane.theme.surface0, pane.elementOpacity) : "transparent")

            GlassFill {
                id: editorCardGlass
                z: -1
                anchors.fill: parent
                radius: parent.radius
                tintColor: pane.theme ? pane.theme.surface0 : "#313244"
                tintAmount: 0.25
            }

            Column {
                id: editorCol
                x: pane.s(14)
                y: pane.s(14)
                width: parent.width - pane.s(28)
                spacing: pane.s(10)

                PluginText {
                    text: pane.tr(pane.isEditingBind ? "bind_edit_title" : "bind_add_title")
                    color: pane.theme ? pane.theme.subtext0 : "transparent"
                    font.pixelSize: pane.s(12)
                    font.bold: true
                }

                Flow {
                    width: parent.width
                    spacing: pane.s(6)

                    Repeater {
                        model: pane.allMods
                        PluginButton {
                            required property string modelData
                            readonly property bool active: pane.editMods.indexOf(modelData) >= 0
                            enabled: !pane.comboLocked
                            opacity: pane.comboLocked ? 0.55 : 1.0
                            text: modelData
                            implicitHeight: Math.round(pane.s(32))
                            horizontalPadding: Math.round(pane.s(12))
                            accentColor: active ? pane.accent : (pane.theme ? pane.theme.surface1 : "transparent")
                            textColor: active
                                ? (pane.theme ? pane.theme.crust : "transparent")
                                : (pane.theme ? pane.theme.text : "transparent")
                            onClicked: if (!pane.comboLocked) pane.toggleMod(modelData)
                        }
                    }

                    PluginInput {
                        id: keyInput
                        plugin: pane.plugin
                        enabled: !pane.comboLocked
                        opacity: pane.comboLocked ? 0.55 : 1.0
                        implicitWidth: Math.round(pane.s(136))
                        placeholderText: pane.tr("bind_key_placeholder")
                        baseColor: pane.theme ? pane.theme.surface1 : "transparent"
                        borderColor: "transparent"
                        validator: RegularExpressionValidator { regularExpression: /[A-Za-z0-9_:\-]{0,40}/ }
                        Binding on text {
                            when: !keyInput.hasFocus
                            value: pane.editKey
                        }
                        onHasFocusChanged: pane.hasInputFocus = keyInput.hasFocus || cmdInput.hasFocus || wsNum.isEditing
                        onTextEdited: t => { pane.editKey = t; pane.formError = ""; }
                    }

                    PluginButton {
                        enabled: !pane.comboLocked
                        opacity: pane.comboLocked ? 0.55 : 1.0
                        text: pane.tr(pane.recording ? "bind_recording" : "bind_record")
                        icon: "󰌌"
                        implicitHeight: Math.round(pane.s(32))
                        accentColor: pane.recording ? pane.pendingColor : (pane.theme ? pane.theme.surface1 : "transparent")
                        textColor: pane.recording
                            ? (pane.theme ? pane.theme.crust : "transparent")
                            : (pane.theme ? pane.theme.text : "transparent")
                        onClicked: {
                            if (pane.comboLocked) return;
                            pane.recording = !pane.recording;
                            if (pane.recording) keyCatcher.forceActiveFocus();
                        }

                        // Lives inside the Record button in header so focusing it never scrolls the ListView
                        Item {
                            id: keyCatcher
                            width: 0
                            height: 0
                            focus: pane.recording
                            Keys.onPressed: event => {
                                if (!pane.recording) return;
                                if (event.key === Qt.Key_Escape) {
                                    pane.recording = false;
                                    event.accepted = true;
                                    return;
                                }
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
                    }
                }

                RowLayout {
                    width: parent.width
                    spacing: pane.s(8)

                    PluginDropdown {
                        plugin: pane.plugin
                        Layout.preferredWidth: Math.round(pane.s(200))
                        options: pane.actionLabels
                        currentIndex: pane.actionIndex
                        baseColor: pane.theme ? pane.theme.surface1 : "transparent"
                        hoverColor: pane.theme ? pane.theme.surface2 : "transparent"
                        dropdownColor: pane.theme ? pane.theme.surface0 : "transparent"
                        borderColor: "transparent"
                        onSelected: idx => {
                            if (idx >= 0 && idx < pane.bindActions.length) {
                                pane.editAction = pane.bindActions[idx];
                                pane.formError = "";
                            }
                        }
                    }

                    PluginInput {
                        id: cmdInput
                        visible: pane.needsCmd
                        Layout.fillWidth: true
                        plugin: pane.plugin
                        placeholderText: pane.tr("bind_cmd_placeholder")
                        baseColor: pane.theme ? pane.theme.surface1 : "transparent"
                        borderColor: "transparent"
                        showClearButton: true
                        Binding on text {
                            when: !cmdInput.hasFocus
                            value: pane.editArg
                        }
                        onHasFocusChanged: pane.hasInputFocus = keyInput.hasFocus || cmdInput.hasFocus || wsNum.isEditing
                        onTextEdited: t => { pane.editArg = t; pane.formError = ""; }
                        onCleared: pane.editArg = ""
                        onAccepted: pane.saveForm()
                    }

                    PluginNumber {
                        id: wsNum
                        visible: pane.needsWs
                        plugin: pane.plugin
                        from: 1
                        to: 20
                        stepSize: 1
                        baseColor: pane.theme ? pane.theme.surface1 : "transparent"
                        buttonColor: pane.theme ? pane.theme.surface2 : "transparent"
                        borderColor: "transparent"
                        Binding on value {
                            when: !wsNum.isEditing
                            value: pane.editWs
                        }
                        onIsEditingChanged: pane.hasInputFocus = keyInput.hasFocus || cmdInput.hasFocus || wsNum.isEditing
                        onTriggered: pane.editWs = Math.round(value)
                    }

                    Item {
                        visible: !pane.needsCmd
                        Layout.fillWidth: true
                    }
                }

                RowLayout {
                    width: parent.width
                    spacing: pane.s(6)

                    PluginButton {
                        text: pane.tr("bind_flag_repeat")
                        implicitHeight: Math.round(pane.s(30))
                        accentColor: pane.editRepeat ? pane.accent : (pane.theme ? pane.theme.surface1 : "transparent")
                        textColor: pane.editRepeat
                            ? (pane.theme ? pane.theme.crust : "transparent")
                            : (pane.theme ? pane.theme.text : "transparent")
                        onClicked: pane.editRepeat = !pane.editRepeat
                    }

                    PluginButton {
                        text: pane.tr("bind_flag_locked")
                        implicitHeight: Math.round(pane.s(30))
                        accentColor: pane.editLocked ? pane.accent : (pane.theme ? pane.theme.surface1 : "transparent")
                        textColor: pane.editLocked
                            ? (pane.theme ? pane.theme.crust : "transparent")
                            : (pane.theme ? pane.theme.text : "transparent")
                        onClicked: pane.editLocked = !pane.editLocked
                    }

                    Item { Layout.fillWidth: true }

                    PluginButton {
                        visible: pane.isEditingBind
                        text: pane.tr("discard")
                        implicitHeight: Math.round(pane.s(32))
                        accentColor: pane.theme ? pane.theme.surface1 : "transparent"
                        textColor: pane.theme ? pane.theme.text : "transparent"
                        onClicked: pane.resetForm()
                    }

                    PluginButton {
                        text: pane.tr(pane.isEditingBind ? "bind_save_btn" : "bind_add_btn")
                        implicitHeight: Math.round(pane.s(32))
                        accentColor: pane.accent
                        textColor: pane.theme ? pane.theme.crust : "transparent"
                        onClicked: pane.saveForm()
                    }
                }

                PluginText {
                    visible: pane.comboLocked && pane.formError.length === 0
                    width: parent.width
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                    text: pane.tr("bind_combo_locked")
                    color: pane.theme ? pane.theme.subtext0 : "transparent"
                    font.pixelSize: pane.s(11)
                }

                PluginText {
                    visible: !pane.comboLocked && pane.conflictsExisting && pane.formError.length === 0
                    width: parent.width
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                    text: pane.tr(pane.canReplaceBind ? "bind_replaces_existing" : "bind_conflict_mango")
                    color: pane.canReplaceBind ? pane.pendingColor : (pane.theme ? pane.theme.red : "transparent")
                    font.pixelSize: pane.s(11)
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

        // ---- Plugin Binds Heading ----
        Item {
            width: parent.width
            height: pane.s(26)
            PluginText {
                x: pane.s(4)
                anchors.bottom: parent.bottom
                anchors.bottomMargin: pane.s(4)
                text: pane.tr("sec_plugin_binds") + " (" + pane.binds.length + ")"
                color: pane.pending ? pane.pendingColor : (pane.theme ? pane.theme.subtext0 : "transparent")
                font.pixelSize: pane.s(12)
                font.bold: true
            }
        }

        PluginText {
            visible: pane.binds.length === 0
            x: pane.s(6)
            text: pane.tr("bind_empty")
            color: pane.theme ? pane.theme.subtext0 : "transparent"
            font.pixelSize: pane.s(12)
        }

        Repeater {
            model: pane.binds
            SettingsRow {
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
                width: pane.contentW
                searchable: false
                stackBelowWidth: 0
                title: detailText
                baseColor: pane.theme ? pane.surf(pane.editIndex === index ? pane.theme.surface1 : pane.theme.surface0) : "transparent"
                hoverColor: pane.theme ? pane.theme.surface1 : "transparent"
                borderWidth: 0
                borderColor: "transparent"
                verticalPadding: pane.s(8)
                horizontalPadding: pane.s(12)

                titleBadge: Component {
                    Rectangle {
                        implicitWidth: comboLbl.implicitWidth + pane.s(14)
                        implicitHeight: pane.s(24)
                        radius: pane.theme ? Math.min(pane.s(7), pane.theme.borderRadius) : pane.s(7)
                        color: pane.theme ? (pane.editIndex === bindCard.index ? pane.theme.surface2 : pane.theme.surface1) : "transparent"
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
                }

                PluginIconButton {
                    icon: "󰏫"
                    size: Math.round(pane.s(30))
                    iconFontSize: Math.round(pane.s(14))
                    accentColor: pane.theme ? (pane.editIndex === bindCard.index ? pane.theme.surface2 : pane.theme.surface1) : "transparent"
                    textColor: pane.theme ? pane.theme.text : "transparent"
                    onClicked: pane.startEdit(bindCard.index)
                }

                PluginIconButton {
                    icon: "󰅖"
                    size: Math.round(pane.s(30))
                    iconFontSize: Math.round(pane.s(14))
                    accentColor: pane.theme ? (pane.editIndex === bindCard.index ? pane.theme.surface2 : pane.theme.surface1) : "transparent"
                    textColor: pane.theme ? pane.theme.red : "transparent"
                    onClicked: pane.removeBind(bindCard.index)
                }
            }
        }

        // ---- Existing Active Binds Heading ----
        Item {
            visible: pane.filteredExisting.length > 0
            width: parent.width
            height: pane.s(28)
            PluginText {
                x: pane.s(4)
                anchors.bottom: parent.bottom
                anchors.bottomMargin: pane.s(4)
                text: pane.tr("sec_existing_binds") + " (" + pane.filteredExisting.length + ")"
                color: pane.theme ? pane.theme.subtext0 : "transparent"
                font.pixelSize: pane.s(12)
                font.bold: true
            }
        }
    }

    // Virtualized active config binds
    model: filteredExisting
    delegate: SettingsRow {
        id: exCard
        required property var modelData
        readonly property string info: {
            const act = String(modelData.action || "");
            const det = String(modelData.detail || "");
            if (!det) return act;
            if (act === "exec_cmd" || act === "exec" || act === "spawn" || act === "spawn-sh") return det;
            return act + " · " + det;
        }

        readonly property bool beingEdited: pane.editExistingCombo !== "" && pane.editExistingCombo === (exCard.modelData.combo || "")

        width: pane.contentW
        searchable: false
        stackBelowWidth: 0
        title: exCard.info
        titleColor: pane.theme ? (exCard.beingEdited ? pane.theme.text : pane.theme.subtext0) : "transparent"
        titlePixelSize: 12
        baseColor: pane.theme ? pane.surf(exCard.beingEdited ? pane.theme.surface1 : pane.theme.surface0) : "transparent"
        hoverColor: pane.theme ? (exCard.beingEdited ? pane.theme.surface2 : pane.theme.surface1) : "transparent"
        borderWidth: 0
        borderColor: "transparent"
        verticalPadding: pane.s(8)
        horizontalPadding: pane.s(12)

        Rectangle {
            implicitWidth: exComboLbl.implicitWidth + pane.s(14)
            implicitHeight: pane.s(24)
            radius: pane.theme ? Math.min(pane.s(7), pane.theme.borderRadius) : pane.s(7)
            color: pane.theme ? (exCard.beingEdited ? pane.theme.surface2 : pane.theme.surface1) : "transparent"
            PluginText {
                id: exComboLbl
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: exCard.modelData.combo || ""
                color: pane.theme ? pane.theme.text : "transparent"
                font.pixelSize: pane.s(11)
            }
        }

        PluginIconButton {
            visible: exCard.modelData.editable === true
            icon: "󰏫"
            size: Math.round(pane.s(28))
            iconFontSize: Math.round(pane.s(13))
            accentColor: pane.theme ? (exCard.beingEdited ? pane.theme.surface2 : pane.theme.surface1) : "transparent"
            textColor: pane.theme ? pane.theme.text : "transparent"
            onClicked: pane.startEditExisting(exCard.modelData)
        }
    }
}
