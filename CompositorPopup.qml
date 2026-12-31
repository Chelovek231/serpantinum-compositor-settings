import QtQuick
import QtQuick.Controls
import QtQuick.Window
import qs.sdk
import qs.reusables

Popup {
    id: root
    focus: true

    function s(v) { return plugin ? plugin.s(v) : v; }
    function tr(k) { return plugin ? plugin.t(k, k) : k; }
    readonly property var theme: plugin ? plugin.theme : null
    readonly property real elementOpacity: (theme && theme.elementOpacity !== undefined) ? theme.elementOpacity : 1.0
    readonly property bool liquidGlass: theme ? Boolean(theme.liquidGlass) : false
    function surf(c) { return liquidGlass ? c : Qt.alpha(c, elementOpacity); }
    readonly property bool hasCompositorPerm: plugin ? plugin.permissions.has("compositor") : false
    readonly property bool hasExecPerm: plugin ? plugin.permissions.has("exec") : false
    readonly property string compositor: (plugin && plugin.compositor) ? plugin.compositor.name : "unknown"
    readonly property string engine: decodeURIComponent(String(Qt.resolvedUrl("engine.py")).replace(/^file:\/\//, ""))

    // Shell invokes handleEscape() on Escape; return true to consume (cancel recording or revert display)
    function handleEscape() {
        if (keybindsPane.recording) {
            keybindsPane.recording = false;
            return true;
        }
        if (root.revertActive) {
            root.revertMonitors();
            return true;
        }
        return false;
    }

    property var supported: []
    property var values: ({})
    property var baseValues: ({})
    property var changed: []
    property var savedBinds: []
    property var bindActions: []
    property bool canUnbind: true
    property bool canReplaceBind: true
    property var existingBinds: []
    property var monitors: []
    property var savedMonitors: ({})
    property var draft: ({})
    property bool busy: false
    property bool loaded: false
    property string status: ""
    property string error: ""
    property int page: 0
    property string searchQuery: ""

    // 15-second safety confirmation after applying display mode changes
    property bool revertActive: false
    property int revertSeconds: 0
    property var revertMonitorsPayload: null
    property var revertLivePayload: null

    readonly property int pendingCount: Object.keys(draft).length
    readonly property bool hasPending: pendingCount > 0

    // Detect when any text field has focus so Tab moves between fields instead of switching categories
    readonly property bool textInputFocused: {
        if (searchBox.hasFocus || keybindsPane.hasInputFocus || displayPane.hasInputFocus) return true;
        const af = Window.activeFocusItem;
        return af !== null && af !== undefined && typeof af.cursorVisible === "boolean";
    }

    // ---- Smooth staged open & close animations (integrated with Main.qml startExit) ----
    property real introMain: 0
    property real introSide: 0
    property real introContent: 0
    property var exitCallback: null

    // ---- Smooth directional tab transition animation ----
    property int prevPage: 0
    property int prevHighlightedPage: 0
    property int pageDir: 1
    property real tabOpacity: 1.0
    property real tabSlide: 0.0
    property int searchScrollPage: -1
    property bool _updatingSearchScroll: false

    ParallelAnimation {
        id: tabAnim
        running: false
        NumberAnimation { target: root; property: "tabOpacity"; from: 0.0; to: 1.0; duration: 200; easing.type: Easing.OutCubic }
        NumberAnimation { target: root; property: "tabSlide"; from: 1.0; to: 0.0; duration: 260; easing.type: Easing.OutExpo }
    }

    function finishExit() {
        if (root.exitCallback) {
            const cb = root.exitCallback;
            root.exitCallback = null;
            cb();
        }
    }

    function startExit(onFinished) {
        introAnim.stop();
        root.exitCallback = onFinished;
        if (!root.visible) {
            root.finishExit();
            return;
        }
        exitAnim.restart();
    }

    function playIntro() {
        exitAnim.stop();
        introMain = 0;
        introSide = 0;
        introContent = 0;
        introAnim.restart();
    }

    ParallelAnimation {
        id: introAnim
        running: false
        NumberAnimation { target: root; property: "introMain"; from: 0; to: 1.0; duration: 540; easing.type: Easing.OutExpo }
        SequentialAnimation {
            PauseAnimation { duration: 45 }
            NumberAnimation { target: root; property: "introSide"; from: 0; to: 1.0; duration: 460; easing.type: Easing.OutCubic }
        }
        SequentialAnimation {
            PauseAnimation { duration: 90 }
            NumberAnimation { target: root; property: "introContent"; from: 0; to: 1.0; duration: 520; easing.type: Easing.OutExpo }
        }
    }

    SequentialAnimation {
        id: exitAnim
        running: false
        ParallelAnimation {
            NumberAnimation { target: root; property: "introContent"; to: 0.0; duration: 150; easing.type: Easing.InCubic }
            NumberAnimation { target: root; property: "introSide"; to: 0.0; duration: 160; easing.type: Easing.InCubic }
            NumberAnimation { target: root; property: "introMain"; to: 0.0; duration: 200; easing.type: Easing.InOutCubic }
        }
        ScriptAction { script: root.finishExit() }
    }

    // ---- Spec builders ----
    function hdr(key) { return { key: key, type: "header" }; }
    function num(key, min, max, step, unit) { return { key: key, type: "slider", min: min, max: max, step: step || 1, unit: unit || "" }; }
    function flag(key) { return { key: key, type: "switch" }; }
    function words(key) { return { key: key, type: "text" }; }
    function clr(key) { return { key: key, type: "color" }; }
    function pick(key, options) { return { key: key, type: "select", options: options }; }

    readonly property var pages: [
        {
            key: "look", icon: "󰖲", rows: [
                hdr("sec_gaps"),
                num("gaps_in", 0, 80, 1, "px"),
                num("gaps_out", 0, 120, 1, "px"),
                num("float_gaps", -1, 100, 1, "px"),
                num("gaps_workspaces", 0, 100, 1, "px"),
                flag("smart_gaps"),
                pick("sway_smart_gaps", ["off", "on", "inverse_outer"]),

                hdr("sec_borders"),
                num("border", 0, 20, 1, "px"),
                flag("border_part_of_window"),
                flag("no_border_when_single"),
                pick("sway_smart_borders", ["off", "on", "no_gaps"]),
                pick("sway_hide_edge_borders", ["none", "vertical", "horizontal", "both", "smart", "smart_no_gaps"]),
                flag("resize_on_border"),
                num("extend_border_grab_area", 0, 100, 1, "px"),
                flag("hover_icon_on_border"),
                num("resize_corner", 0, 4, 1),
                flag("focus_ring"),
                num("focus_ring_width", 1, 20, 1, "px"),

                hdr("sec_corners_opacity"),
                num("radius", 0, 40, 1, "px"),
                num("rounding_power", 1, 10, 0.25),
                flag("no_radius_when_single"),
                num("active_opacity", 0.1, 1, 0.05),
                num("inactive_opacity", 0.1, 1, 0.05),
                num("fullscreen_opacity", 0.1, 1, 0.05),

                hdr("sec_dimming"),
                flag("dim_inactive"),
                num("dim_strength", 0, 1, 0.05),
                flag("dim_modal"),
                num("dim_special", 0, 1, 0.05),
                num("dim_around", 0, 1, 0.05),

                hdr("sec_snapping"),
                flag("snap_enabled"),
                num("snap_window_gap", 0, 100, 1, "px"),
                num("snap_monitor_gap", 0, 100, 1, "px"),
                flag("snap_border_overlap"),
                flag("snap_respect_gaps"),

                hdr("sec_titlebar"),
                pick("title_bar_mode", ["off", "on", "negotiated", "forced"]),
                num("title_bar_height", 16, 64, 1, "px"),
                pick("title_align", ["left", "center", "right"]),
                pick("title_bar_button_position", ["right", "left"]),
                pick("title_bar_button_glyph", ["hover", "always", "never"]),
                flag("title_bar_button_background"),
                num("sway_titlebar_border", 0, 10, 1, "px"),

                hdr("sec_colors"),
                clr("col_active_border"),
                clr("col_inactive_border"),
                clr("col_urgent_border"),
                clr("focus_ring_active_color"),
                clr("focus_ring_inactive_color"),
                clr("background_color")
            ]
        },
        {
            key: "layout", icon: "󰕰", rows: [
                hdr("sec_layout_general"),
                pick("hypr_layout", ["dwindle", "master", "scrolling", "monocle"]),
                pick("umbriel_layout", ["scrolling", "dwindle", "master", "stacking"]),
                pick("umbriel_client_maximize", ["column", "edges"]),
                flag("umbriel_stacking_drop_zones"),
                pick("sway_default_orientation", ["auto", "horizontal", "vertical"]),
                pick("sway_workspace_layout", ["default", "stacking", "tabbed"]),
                pick("sway_tiling_drag", ["enable", "disable", "titlebar", "modifier"]),
                num("single_window_aspect_tolerance", 0, 1, 0.05),

                hdr("sec_dwindle"),
                pick("dwindle_force_split", [{ value: 0, label: "opt_mouse" }, { value: 1, label: "opt_left_top" }, { value: 2, label: "opt_right_bottom" }]),
                flag("dwindle_preserve_split"),
                flag("dwindle_smart_split"),
                flag("dwindle_smart_resizing"),
                flag("dwindle_permanent_direction_override"),
                num("dwindle_special_scale_factor", 0.1, 1, 0.05),
                num("dwindle_split_width_multiplier", 0.2, 3, 0.1),
                flag("dwindle_use_active_for_splits"),
                num("dwindle_default_split_ratio", 0.15, 1.85, 0.05),
                pick("dwindle_split_bias", [{ value: 0, label: "opt_bias_current" }, { value: 1, label: "opt_bias_new" }]),
                flag("dwindle_precise_mouse_move"),
                flag("mango_dwindle_drop_simple_split"),
                flag("mango_dwindle_manual_split"),

                hdr("sec_master"),
                num("master_mfact", 0.1, 0.9, 0.05),
                pick("master_new_status", ["slave", "master", "inherit"]),
                flag("master_new_on_top"),
                pick("master_new_on_active", ["none", "before", "after"]),
                pick("master_orientation", ["left", "right", "top", "bottom", "center"]),
                flag("master_allow_small_split"),
                num("master_special_scale_factor", 0.1, 1, 0.05),
                num("master_slave_count_center", 0, 10, 1),
                pick("master_center_fallback", ["left", "right", "top", "bottom"]),
                flag("master_center_ignores_reserved"),
                flag("master_smart_resizing"),
                flag("master_drop_at_cursor"),
                flag("master_always_keep_position"),
                flag("master_focus_master_on_close"),
                num("mango_default_master_count", 1, 5, 1),
                num("mango_tag_num", 1, 20, 1),

                hdr("sec_scrolling"),
                num("scrolling_column_width", 0.15, 1, 0.05),
                flag("scrolling_fullscreen_on_one"),
                pick("scrolling_focus_fit_method", [{ value: 0, label: "opt_center" }, { value: 1, label: "opt_fit" }]),
                pick("scrolling_follow_focus", [{ value: 0, label: "opt_off" }, { value: 1, label: "opt_click_auto" }, { value: 2, label: "opt_always" }]),
                num("scrolling_follow_min_visible", 0, 1, 0.05),
                words("scrolling_explicit_widths"),
                pick("scrolling_direction", ["right", "left", "down", "up"]),
                flag("scrolling_wrap_focus"),
                flag("scrolling_wrap_swapcol"),
                pick("niri_center_focused_column", ["never", "always", "on-overflow"]),
                flag("niri_always_center_single"),
                flag("niri_empty_ws_above_first"),
                pick("niri_default_column_display", ["normal", "tabbed"]),
                num("niri_strut_top", 0, 200, 2, "px"),
                num("niri_strut_bottom", 0, 200, 2, "px"),
                num("niri_strut_left", 0, 200, 2, "px"),
                num("niri_strut_right", 0, 200, 2, "px"),
                num("mango_scroller_structs", 0, 200, 2, "px"),
                flag("mango_scroller_focus_center"),
                flag("mango_scroller_prefer_center"),
                flag("mango_edge_scroller_pointer_focus"),
                num("mango_scroller_single_prop", 0.1, 1, 0.05),

                hdr("sec_monocle_scratchpad"),
                flag("mango_monocle_tab_mode"),
                flag("mango_monocle_no_border"),
                flag("mango_monocle_no_gap"),
                flag("mango_monocle_no_radius"),
                flag("mango_deck_tab_mode"),
                num("mango_scratchpad_width", 0.2, 1, 0.05),
                num("mango_scratchpad_height", 0.2, 1, 0.05)
            ]
        },
        {
            key: "blur_tab", icon: "󰂵", rows: [
                hdr("sec_blur_core"),
                flag("blur"),
                num("blur_size", 1, 40, 1),
                num("blur_passes", 1, 8, 1),
                num("blur_variant", 0, 10, 1),
                flag("blur_new_optimizations"),
                flag("blur_ignore_opacity"),
                flag("blur_xray"),
                flag("blur_proportional"),
                flag("blur_layer"),
                flag("blur_special"),
                flag("blur_popups"),
                num("blur_popups_ignorealpha", 0, 1, 0.05),
                flag("blur_input_methods"),
                num("blur_input_methods_ignorealpha", 0, 1, 0.05),
                flag("blur_client_requests"),

                hdr("sec_blur_color"),
                num("blur_noise", 0, 1, 0.01),
                num("blur_contrast", 0, 2, 0.05),
                num("blur_brightness", 0, 2, 0.05),
                num("blur_vibrancy", 0, 1, 0.05),
                num("blur_vibrancy_darkness", 0, 1, 0.05),
                num("blur_saturation", 0, 2, 0.05),

                hdr("sec_blur_special"),
                num("blur_glass_refraction", 0, 20, 1),
                num("blur_glass_size", 4, 256, 4),
                num("blur_glass_roughness", 0, 1, 0.05),
                num("blur_acrylic_refraction", 0, 48, 1),
                num("blur_acrylic_bulb", 4, 256, 4),
                num("blur_acrylic_clarity", 0, 1, 0.05),
                num("blur_acrylic_aberration", 0, 0.25, 0.005),
                clr("blur_acrylic_tint"),
                num("blur_aurora_speed", 0, 10, 0.25),
                num("blur_aurora_intensity", 0, 1, 0.05),
                num("blur_haze_intensity", 0, 1, 0.05),
                num("blur_haze_iridescence", 0, 1, 0.05),
                num("blur_ripple_strength", 0, 32, 1),
                num("blur_ripple_radius", 1, 1000, 10),
                num("blur_ripple_duration", 0.1, 5, 0.1, "s"),
                num("blur_water_strength", 0, 32, 1),
                num("blur_water_speed", 0, 10, 0.1)
            ]
        },
        {
            key: "effects", icon: "󱁉", rows: [
                hdr("sec_shadows"),
                flag("shadows"),
                num("shadow_range", 0, 100, 1, "px"),
                num("shadow_spread", 0, 60, 1, "px"),
                num("shadow_render_power", 1, 4, 1),
                flag("shadow_sharp"),
                num("shadow_scale", 0.1, 2, 0.05),
                num("shadow_offset_x", -50, 50, 1, "px"),
                num("shadow_offset_y", -50, 50, 1, "px"),
                clr("shadow_color"),
                clr("shadow_color_inactive"),
                flag("shadow_only_floating"),
                flag("layer_shadows"),
                flag("shadow_draw_behind"),

                hdr("sec_glow"),
                flag("glow"),
                num("glow_range", 0, 100, 1, "px"),
                num("glow_render_power", 1, 4, 1),
                clr("glow_color"),
                clr("glow_color_inactive"),

                hdr("sec_motion_wobble"),
                flag("motion_blur"),
                num("motion_blur_samples", 1, 64, 1),
                flag("wobble"),
                num("wobble_mesh", 2, 32, 1),
                num("wobble_stiffness", 10, 1000, 10),
                num("wobble_damping", 1, 100, 1),
                num("wobble_mass", 0.1, 10, 0.1),
                num("wobble_intensity", 0, 2, 0.05),
                words("screen_shader")
            ]
        },
        {
            key: "animations_tab", icon: "󰪏", rows: [
                hdr("sec_anim_general"),
                flag("animations"),
                flag("workspace_wraparound"),
                flag("animate_manual_resizes"),
                flag("animate_mouse_windowdragging"),
                num("niri_anim_slowdown", 0.1, 5, 0.1),
                num("umbriel_anim_duration", 50, 1500, 25, "ms"),
                words("umbriel_anim_curve"),
                num("umbriel_anim_win_in_scale", 0.1, 1, 0.05),
                num("umbriel_anim_win_out_scale", 0.1, 1, 0.05),

                hdr("sec_anim_mango"),
                flag("mango_layer_animations"),
                pick("mango_anim_type_open", ["slide", "zoom"]),
                pick("mango_anim_type_close", ["slide", "zoom"]),
                flag("mango_anim_fade_in"),
                flag("mango_anim_fade_out"),
                pick("mango_tag_anim_dir", [{ value: 0, label: "opt_vertical" }, { value: 1, label: "opt_horizontal" }]),
                num("mango_zoom_initial_ratio", 0.1, 1, 0.05),
                num("mango_zoom_end_ratio", 0.1, 1, 0.05),
                num("mango_anim_dur_open", 0, 2000, 25, "ms"),
                num("mango_anim_dur_close", 0, 2000, 25, "ms"),
                num("mango_anim_dur_move", 0, 2000, 25, "ms"),
                num("mango_anim_dur_tag", 0, 2000, 25, "ms"),
                num("mango_anim_dur_focus", 0, 2000, 25, "ms")
            ]
        },
        {
            key: "groups", icon: "󰓩", rows: [
                hdr("sec_groups"),
                flag("group_auto_group"),
                flag("group_insert_after_current"),
                flag("group_focus_removed_window"),
                flag("group_merge_on_drag"),
                flag("group_merge_on_groupbar"),
                pick("group_drag_into_group", [{ value: 0, label: "opt_off" }, { value: 1, label: "opt_on" }, { value: 2, label: "opt_groupbar_only" }]),
                flag("group_on_movetoworkspace"),

                hdr("sec_groupbar"),
                flag("groupbar_enabled"),
                flag("groupbar_disable_when_only"),
                num("groupbar_height", 1, 64, 1, "px"),
                num("groupbar_font_size", 4, 40, 1, "px"),
                words("groupbar_font_family"),
                flag("groupbar_gradients"),
                flag("groupbar_stacked"),
                flag("groupbar_render_titles"),
                flag("groupbar_scrolling"),
                flag("groupbar_middle_click_close"),
                num("groupbar_rounding", 0, 40, 1, "px"),
                num("groupbar_indicator_height", 0, 32, 1, "px"),
                num("groupbar_indicator_gap", 0, 32, 1, "px"),
                num("groupbar_gaps_in", 0, 20, 1, "px"),
                num("groupbar_gaps_out", 0, 20, 1, "px"),
                flag("groupbar_keep_upper_gap"),
                flag("groupbar_blur"),
                clr("groupbar_col_active"),
                clr("groupbar_col_inactive"),

                hdr("sec_niri_tabs"),
                flag("niri_tab_indicator"),
                flag("niri_tab_hide_single"),
                flag("niri_tab_place_within"),
                pick("niri_tab_position", ["left", "right", "top", "bottom"]),
                num("niri_tab_width", 1, 30, 1, "px"),
                num("niri_tab_gap", 0, 30, 1, "px"),
                num("niri_tab_gaps_between", 0, 20, 1, "px"),
                num("niri_tab_corner_radius", 0, 20, 1, "px")
            ]
        },
        {
            key: "overview", icon: "󱂬", rows: [
                hdr("sec_overview"),
                num("niri_overview_zoom", 0.1, 1, 0.05),
                clr("niri_overview_backdrop"),
                flag("niri_hotkey_overlay_skip"),
                flag("mango_enable_hotarea"),
                num("mango_hotarea_size", 1, 50, 1, "px"),
                flag("mango_hotarea_disable_fs"),
                num("mango_overview_gap_inner", 0, 60, 1, "px"),
                num("mango_overview_gap_outer", 0, 100, 2, "px"),
                num("mango_ws_overview_border", 0, 20, 1, "px"),
                num("mango_ws_overview_gap", 0, 40, 1, "px"),
                pick("mango_ws_overview_scroll_dir", ["vertical", "horizontal"]),
                num("mango_ws_overview_unfocused_dim", 0, 1, 0.05),

                hdr("sec_workspaces_binds"),
                pick("workspace_back_and_forth", [{ value: 0, label: "opt_off" }, { value: 1, label: "opt_on" }, { value: 2, label: "opt_monitor" }]),
                flag("sway_ws_back_and_forth"),
                flag("hide_special_on_ws_change"),
                flag("allow_workspace_cycles"),
                pick("workspace_center_on", [{ value: 0, label: "opt_ws_center" }, { value: 1, label: "opt_last_win" }]),
                pick("focus_preferred_method", [{ value: 0, label: "opt_history" }, { value: 1, label: "opt_length" }]),
                flag("movefocus_cycles_fullscreen"),
                flag("movefocus_cycles_groupfirst"),
                flag("window_dir_monitor_fallback"),
                flag("allow_pin_fullscreen"),
                num("drag_threshold", 0, 100, 1, "px"),
                flag("drag_center_window"),
                flag("pass_mouse_when_bound"),
                num("scroll_event_delay", 0, 2000, 25, "ms"),
                flag("disable_keybind_grabbing"),
                pick("sway_focus_wrapping", ["yes", "no", "force", "workspace"]),
                pick("sway_focus_on_activation", ["smart", "urgent", "focus", "none"]),
                pick("sway_popup_during_fs", ["smart", "ignore", "leave_fullscreen"]),
                flag("sway_show_marks")
            ]
        },
        {
            key: "keyboard", icon: "󰌌", rows: [
                hdr("sec_xkb"),
                words("kb_layout"),
                words("kb_variant"),
                words("kb_model"),
                words("kb_options"),
                words("kb_rules"),
                pick("niri_track_layout", ["global", "window"]),

                hdr("sec_kb_behavior"),
                num("repeat_rate", 1, 120, 1),
                num("repeat_delay", 100, 2000, 25, "ms"),
                flag("numlock_by_default"),
                flag("sway_capslock"),
                flag("resolve_binds_by_sym")
            ]
        },
        {
            key: "mouse", icon: "󰍽", rows: [
                hdr("sec_pointer"),
                num("mouse_speed", -1, 1, 0.05),
                flag("mouse_flat"),
                flag("force_no_accel"),
                flag("mouse_natural"),
                flag("mouse_left_handed"),
                flag("mouse_middle_emulation"),
                num("scroll_factor", 0.1, 10, 0.1),
                pick("scroll_method", [{ value: "2fg", label: "opt_2fg" }, { value: "edge", label: "opt_edge" }, { value: "on_button_down", label: "opt_button" }, { value: "no_scroll", label: "opt_off" }]),
                num("scroll_button", 0, 300, 1),
                flag("scroll_button_lock"),
                num("input_rotation", 0, 359, 5, "°"),
                pick("emulate_discrete_scroll", [{ value: 0, label: "opt_off" }, { value: 1, label: "opt_non_std" }, { value: 2, label: "opt_always" }]),
                pick("off_window_axis_events", [{ value: 0, label: "opt_ignore" }, { value: 1, label: "opt_send_out" }, { value: 2, label: "opt_warp" }, { value: 3, label: "opt_warp_edge" }]),

                hdr("sec_focus"),
                flag("follow_mouse"),
                num("follow_mouse_threshold", 0, 500, 5, "px"),
                num("follow_mouse_shrink", 0, 100, 2, "px"),
                flag("mouse_refocus"),
                pick("focus_on_close", [{ value: 0, label: "opt_next_win" }, { value: 1, label: "opt_under_cursor" }, { value: 2, label: "opt_recent" }]),
                pick("float_switch_override_focus", [{ value: 0, label: "opt_off" }, { value: 1, label: "opt_tile_float" }, { value: 2, label: "opt_all" }]),
                flag("swallow_focus_click"),
                flag("no_focus_fallback"),
                flag("special_fallthrough"),
                flag("focus_on_activate"),
                flag("mouse_move_focuses_monitor"),
                flag("always_follow_on_dnd"),
                flag("umbriel_hover_raises"),
                num("umbriel_hover_raise_delay", 0, 3000, 50, "ms"),
                flag("umbriel_refocus_raises"),
                flag("mango_focus_cross_monitor"),
                flag("mango_focus_cross_tag"),
                flag("mango_drag_tile_to_tile")
            ]
        },
        {
            key: "touchpad", icon: "󰟸", rows: [
                hdr("sec_touchpad"),
                flag("tp_disable"),
                flag("tp_tap"),
                flag("tp_tap_and_drag"),
                flag("tp_drag_lock"),
                flag("tp_natural"),
                flag("tp_dwt"),
                flag("tp_dwtp"),
                num("tp_scroll_factor", 0.1, 10, 0.1),
                flag("tp_clickfinger"),
                flag("tp_middle_emulation"),
                pick("tp_tap_button_map", ["lrm", "lmr"]),
                flag("tp_left_handed"),
                flag("tp_flip_x"),
                flag("tp_flip_y"),
                pick("tp_drag_3fg", [{ value: 0, label: "opt_off" }, { value: 1, label: "opt_3fg" }, { value: 2, label: "opt_4fg" }]),
                flag("tp_disabled_on_ext_mouse"),
                num("tp_accel_speed", -1, 1, 0.05),
                flag("tp_flat"),

                hdr("sec_gestures"),
                num("gesture_swipe_distance", 50, 1500, 25, "px"),
                flag("gesture_swipe_invert"),
                flag("gesture_swipe_touch"),
                flag("gesture_swipe_touch_invert"),
                num("gesture_swipe_min_speed", 0, 200, 5),
                num("gesture_swipe_cancel_ratio", 0, 1, 0.05),
                flag("gesture_swipe_create_new"),
                flag("gesture_swipe_dir_lock"),
                num("gesture_swipe_dir_lock_thresh", 0, 200, 5, "px"),
                flag("gesture_swipe_forever"),
                flag("gesture_swipe_use_r"),
                num("gesture_close_timeout", 100, 2000, 50, "ms"),
                flag("gesture_scroll_snap_grid"),
                flag("gesture_scroll_snap_cursor"),
                num("mango_swipe_min_threshold", 1, 100, 1)
            ]
        },
        {
            key: "cursor", icon: "󰇀", rows: [
                hdr("sec_cursor_look"),
                words("cursor_theme"),
                num("cursor_size", 8, 96, 2, "px"),
                flag("cursor_invisible"),
                flag("cursor_enable_hyprcursor"),
                flag("cursor_sync_gsettings"),
                words("cursor_default_monitor"),

                hdr("sec_cursor_hide_warp"),
                num("cursor_inactive_timeout", 0, 120, 1, "s"),
                flag("cursor_hide_on_key_press"),
                flag("cursor_hide_on_touch"),
                flag("cursor_hide_on_tablet"),
                flag("cursor_no_warps"),
                flag("warp_mouse_to_focus"),
                pick("sway_mouse_warping", ["output", "container", "none"]),
                flag("cursor_persistent_warps"),
                pick("cursor_warp_on_ws", [{ value: 0, label: "opt_off" }, { value: 1, label: "opt_on" }, { value: 2, label: "opt_force" }]),
                pick("cursor_warp_on_mon", [{ value: -1, label: "opt_inherit" }, { value: 0, label: "opt_off" }, { value: 1, label: "opt_on" }, { value: 2, label: "opt_force" }]),
                pick("cursor_warp_on_special", [{ value: 0, label: "opt_off" }, { value: 1, label: "opt_on" }, { value: 2, label: "opt_force" }]),

                hdr("sec_cursor_adv"),
                pick("cursor_no_hw", [{ value: 0, label: "opt_off" }, { value: 1, label: "opt_on" }, { value: 2, label: "opt_auto" }]),
                pick("cursor_no_break_fs_vrr", [{ value: 0, label: "opt_off" }, { value: 1, label: "opt_on" }, { value: 2, label: "opt_auto" }]),
                num("cursor_min_refresh_rate", 10, 360, 2, "Hz"),
                num("cursor_hotspot_padding", 0, 20, 1, "px"),
                num("cursor_zoom_factor", 1, 10, 0.25),
                flag("cursor_zoom_rigid"),
                flag("cursor_zoom_disable_aa"),
                flag("cursor_zoom_detached")
            ]
        },
        {
            key: "system", icon: "󰍛", rows: [
                hdr("sec_render"),
                pick("vrr", [{ value: 0, label: "opt_off" }, { value: 1, label: "opt_on" }, { value: 2, label: "opt_fullscreen" }, { value: 3, label: "opt_fs_media" }]),
                flag("allow_tearing"),
                pick("direct_scanout", [{ value: 0, label: "opt_off" }, { value: 1, label: "opt_on" }, { value: 2, label: "opt_auto" }]),
                flag("cm_enabled"),
                pick("cm_auto_hdr", [{ value: 0, label: "opt_off" }, { value: 1, label: "opt_hdr" }, { value: 2, label: "opt_hdr_edid" }]),
                pick("cm_sdr_eotf", ["default", "srgb", "gamma22"]),
                flag("send_content_type"),
                flag("new_render_scheduling"),
                flag("async_commit"),
                pick("non_shader_cm", [{ value: 0, label: "opt_off" }, { value: 1, label: "opt_always" }, { value: 2, label: "opt_fullscreen" }, { value: 3, label: "opt_auto" }]),
                pick("use_fp16", [{ value: 0, label: "opt_off" }, { value: 1, label: "opt_on" }, { value: 2, label: "opt_auto" }]),
                flag("expand_undersized"),
                flag("xp_mode"),
                pick("ctm_animation", [{ value: 0, label: "opt_off" }, { value: 1, label: "opt_on" }, { value: 2, label: "opt_auto" }]),
                flag("nvidia_anti_flicker"),
                flag("vfr"),
                pick("damage_tracking", [{ value: 0, label: "opt_off" }, { value: 1, label: "opt_monitor" }, { value: 2, label: "opt_full" }]),
                num("render_unfocused_fps", 1, 120, 1, "fps"),
                pick("prefer_hdr", [{ value: 0, label: "opt_off" }, { value: 1, label: "opt_on" }, { value: 2, label: "opt_auto" }]),

                hdr("sec_xwayland"),
                flag("xwayland_enabled"),
                flag("xwayland_nearest"),
                flag("xwayland_zero_scaling"),
                flag("xwayland_native_res"),
                flag("xwayland_xsettings"),

                hdr("sec_misc"),
                words("font_family"),
                flag("disable_hyprland_logo"),
                flag("disable_splash_rendering"),
                pick("force_default_wallpaper", [{ value: -1, label: "opt_random" }, { value: 0, label: "opt_off" }, { value: 1, label: "opt_1" }, { value: 2, label: "opt_2" }]),
                flag("mouse_move_dpms"),
                flag("key_press_dpms"),
                flag("layers_hog_kb_focus"),
                flag("disable_autoreload"),
                flag("enable_swallow"),
                words("swallow_regex"),
                flag("allow_lock_restore"),
                flag("session_lock_xray"),
                flag("session_lock_blur"),
                flag("close_special_on_empty"),
                pick("on_focus_under_fs", [{ value: 0, label: "opt_behind" }, { value: 1, label: "opt_takeover" }, { value: 2, label: "opt_unfullscreen" }]),
                pick("exit_win_retains_fs", [{ value: 0, label: "opt_off" }, { value: 1, label: "opt_on" }, { value: 2, label: "opt_maximized" }, { value: 3, label: "opt_both" }]),
                pick("initial_ws_tracking", [{ value: 0, label: "opt_off" }, { value: 1, label: "opt_single" }, { value: 2, label: "opt_persistent" }]),
                flag("middle_click_paste"),
                flag("enable_anr_dialog"),
                num("anr_missed_pings", 1, 20, 1),
                flag("screencopy_force_8b"),
                flag("size_limits_tiled"),
                flag("disable_scale_notif"),
                flag("modal_parent_blocking"),
                flag("no_update_news"),
                flag("no_donation_nag"),
                flag("niri_prefer_no_csd"),
                flag("niri_disable_power_key"),
                flag("mango_idle_ignore_visible"),
                flag("mango_idle_when_fs"),
                flag("mango_float_full_to_top"),

                hdr("sec_debug"),
                flag("debug_overlay"),
                flag("debug_damage_blink"),
                flag("debug_disable_logs"),
                flag("debug_suppress_errors"),
                num("debug_error_limit", 1, 20, 1)
            ]
        }
    ]

    function filterPageRows(rows) {
        const out = [];
        let pendingHdr = null;
        for (let i = 0; i < rows.length; i++) {
            const r = rows[i];
            if (r.type === "header") {
                pendingHdr = r;
            } else if (supported.indexOf(r.key) >= 0) {
                if (pendingHdr) {
                    out.push(pendingHdr);
                    pendingHdr = null;
                }
                out.push(r);
            }
        }
        return out;
    }

    readonly property bool hasMonitors: monitors.length > 0
    readonly property bool hasBindActions: bindActions.length > 0

    readonly property var visiblePages: {
        const res = [];
        for (let i = 0; i < pages.length; i++) {
            const p = pages[i];
            const filtered = filterPageRows(p.rows);
            if (filtered.some(r => r.type !== "header")) {
                res.push({ key: p.key, icon: p.icon, rows: filtered, isKeybinds: false, isDisplay: false });
            }
            if (p.key === "look" && hasMonitors) {
                res.push({ key: "display", icon: "󰍹", rows: [], isKeybinds: false, isDisplay: true });
            }
            if (p.key === "keyboard" && hasBindActions) {
                res.push({ key: "keybinds", icon: "󰌓", rows: [], isKeybinds: true, isDisplay: false });
            }
        }
        return res;
    }

    readonly property bool onKeybindsPage: visiblePages.length > 0 && visiblePages[Math.min(page, visiblePages.length - 1)].isKeybinds === true
    readonly property bool onDisplayPage: visiblePages.length > 0 && visiblePages[Math.min(page, visiblePages.length - 1)].isDisplay === true
    readonly property bool isSearching: searchQuery.trim().length > 0 && !onKeybindsPage
    readonly property var effectiveBinds: Object.prototype.hasOwnProperty.call(draft, "__binds") ? draft["__binds"] : savedBinds
    readonly property var draftMonitors: Object.prototype.hasOwnProperty.call(draft, "__monitors") ? draft["__monitors"] : ({})

    readonly property var displaySearchEntries: [
        { key: "mon_resolution", kw: "resolution monitor display screen width height размер разрешение монитор экран" },
        { key: "mon_refresh", kw: "refresh rate hz fps frequency частота герцовка обновление" },
        { key: "mon_aspect", kw: "aspect ratio proportion 16:9 16:10 4:3 21:9 соотношение сторон пропорция" },
        { key: "mon_scale", kw: "scale dpi hidpi zoom масштаб экран" },
        { key: "mon_rotation", kw: "rotation transform orientation portrait landscape поворот ориентация" },
        { key: "mon_flip", kw: "flip mirror horizontal отразить зеркало" },
        { key: "mon_custom_toggle", kw: "custom mode resolution hz edid свой пользовательский режим" }
    ]

    function jumpToPageKey(targetKey) {
        searchQuery = "";
        searchBox.text = "";
        for (let i = 0; i < visiblePages.length; i++) {
            if (visiblePages[i].key === targetKey) {
                page = i;
                ensureTabVisible(i);
                break;
            }
        }
        root.forceActiveFocus();
    }

    readonly property var displayedRows: {
        if (!visiblePages.length || onKeybindsPage) return [];
        const q = searchQuery.trim().toLowerCase();
        if (!q) {
            if (onDisplayPage) return [];
            return visiblePages[Math.min(page, visiblePages.length - 1)].rows;
        }
        const matches = [];
        for (let i = 0; i < visiblePages.length; i++) {
            const p = visiblePages[i];
            if (p.isKeybinds) continue;
            if (p.isDisplay) {
                let addedDispHdr = false;
                const tabMatch = tr("display").toLowerCase().indexOf(q) >= 0 || "display".indexOf(q) >= 0;
                for (let d = 0; d < displaySearchEntries.length; d++) {
                    const e = displaySearchEntries[d];
                    const lbl = tr(e.key).toLowerCase();
                    if (tabMatch || lbl.indexOf(q) >= 0 || e.kw.indexOf(q) >= 0) {
                        if (!addedDispHdr) {
                            matches.push({ key: "display", type: "header", pageIndex: i });
                            addedDispHdr = true;
                        }
                        matches.push({ key: e.key, type: "jump", targetKey: "display", pageIndex: i });
                    }
                }
                continue;
            }
            let addedPageHdr = false;
            for (let j = 0; j < p.rows.length; j++) {
                const r = p.rows[j];
                if (r.type === "header") continue;
                const label = tr(r.key).toLowerCase();
                if (label.indexOf(q) >= 0 || r.key.toLowerCase().indexOf(q) >= 0) {
                    if (!addedPageHdr) {
                        matches.push({ key: p.key, type: "header", pageIndex: i });
                        addedPageHdr = true;
                    }
                    matches.push(Object.assign({ pageIndex: i }, r));
                }
            }
        }
        return matches;
    }

    readonly property var searchMatchedPages: {
        if (!isSearching) return [];
        const out = [];
        for (let i = 0; i < displayedRows.length; i++) {
            const r = displayedRows[i];
            if (r.type === "header" && r.pageIndex !== undefined && out.indexOf(r.pageIndex) < 0) {
                out.push(r.pageIndex);
            }
        }
        return out;
    }

    readonly property int highlightedPage: {
        if (!visiblePages.length) return -1;
        if (isSearching) {
            if (searchScrollPage >= 0 && searchMatchedPages.indexOf(searchScrollPage) >= 0) return searchScrollPage;
            return searchMatchedPages.length > 0 ? searchMatchedPages[0] : -1;
        }
        return page;
    }

    function pageHasPending(p) {
        if (p.isKeybinds) return Object.prototype.hasOwnProperty.call(draft, "__binds");
        if (p.isDisplay) return Object.prototype.hasOwnProperty.call(draft, "__monitors");
        for (let i = 0; i < p.rows.length; i++) {
            const r = p.rows[i];
            if (r.type !== "header" && Object.prototype.hasOwnProperty.call(draft, r.key)) return true;
        }
        return false;
    }

    function monitorSame(a, b) {
        if (!a || !b) return false;
        return Math.round(Number(a.width || 0)) === Math.round(Number(b.width || 0))
            && Math.round(Number(a.height || 0)) === Math.round(Number(b.height || 0))
            && Math.abs(Number(a.refresh || 0) - Number(b.refresh || 0)) < 0.0005
            && Math.abs(Number(a.scale || 1) - Number(b.scale || 1)) < 0.005
            && (Math.round(Number(a.transform || 0)) % 8) === (Math.round(Number(b.transform || 0)) % 8)
            && Boolean(a.custom) === Boolean(b.custom);
    }

    function liveMonitorByName(name) {
        for (let i = 0; i < monitors.length; i++) {
            if (monitors[i].name === name) return monitors[i];
        }
        return null;
    }

    function stageMonitor(name, cfg) {
        const next = Object.assign({}, draft);
        const mons = Object.assign({}, next["__monitors"] || ({}));
        const baseline = Object.prototype.hasOwnProperty.call(savedMonitors, name)
            ? savedMonitors[name]
            : liveMonitorByName(name);
        if (baseline && monitorSame(cfg, baseline)) {
            delete mons[name];
        } else {
            mons[name] = cfg;
        }
        if (Object.keys(mons).length > 0) next["__monitors"] = mons;
        else delete next["__monitors"];
        draft = next;
        error = "";
    }

    function clearMonitor(name) {
        const next = Object.assign({}, draft);
        const mons = Object.assign({}, next["__monitors"] || ({}));
        if (Object.prototype.hasOwnProperty.call(mons, name)) {
            if (mons[name] !== null && Object.prototype.hasOwnProperty.call(savedMonitors, name)) {
                mons[name] = null;
            } else {
                delete mons[name];
            }
        } else if (Object.prototype.hasOwnProperty.call(savedMonitors, name)) {
            mons[name] = null;
        }
        if (Object.keys(mons).length > 0) next["__monitors"] = mons;
        else delete next["__monitors"];
        draft = next;
        error = "";
    }

    function stageBinds(nextList) {
        const next = Object.assign({}, draft);
        if (JSON.stringify(nextList) === JSON.stringify(savedBinds)) {
            delete next["__binds"];
        } else {
            next["__binds"] = nextList;
        }
        draft = next;
        error = "";
    }

    function effectiveValue(key) {
        if (Object.prototype.hasOwnProperty.call(draft, key)) {
            return draft[key] === null ? baseValues[key] : draft[key];
        }
        return values[key];
    }

    function isRowPending(key) {
        return Object.prototype.hasOwnProperty.call(draft, key);
    }

    function isRowChanged(key) {
        if (Object.prototype.hasOwnProperty.call(draft, key) && draft[key] === null) return false;
        return changed.indexOf(key) >= 0;
    }

    function stage(key, value) {
        const next = Object.assign({}, draft);
        if (value === null) {
            if (changed.indexOf(key) >= 0) next[key] = null;
            else delete next[key];
        } else if (values[key] !== undefined && values[key] === value) {
            delete next[key];
        } else {
            next[key] = value;
        }
        draft = next;
        error = "";
    }

    function clearRow(key) {
        const next = Object.assign({}, draft);
        if (Object.prototype.hasOwnProperty.call(next, key)) {
            delete next[key];
        } else if (changed.indexOf(key) >= 0) {
            next[key] = null;
        }
        draft = next;
        error = "";
    }

    function discardDraft() {
        draft = ({});
        error = "";
    }

    function keepMonitors() {
        revertTimer.stop();
        revertActive = false;
        revertSeconds = 0;
        revertMonitorsPayload = null;
        revertLivePayload = null;
        status = tr("saved");
        fadeStatus.restart();
    }

    function revertMonitors() {
        revertTimer.stop();
        const monPayload = revertMonitorsPayload;
        const livePayload = revertLivePayload;
        revertActive = false;
        revertSeconds = 0;
        revertMonitorsPayload = null;
        revertLivePayload = null;
        if (!monPayload) return;
        const changes = { "__monitors": monPayload };
        if (livePayload && Object.keys(livePayload).length > 0) {
            changes["__revert_live"] = livePayload;
        }
        call(changes, true);
    }

    function applyDraft() {
        if (busy || !hasPending) return;
        if (revertActive) keepMonitors();
        call(Object.assign({}, draft), false);
    }

    function call(changes, isRevert) {
        if (!plugin) return;
        if (!hasCompositorPerm) {
            loaded = true;
            busy = false;
            error = tr("perm_compositor_missing");
            return;
        }
        if (!hasExecPerm) {
            loaded = true;
            busy = false;
            error = tr("perm_exec_missing");
            return;
        }
        const sent = changes ? JSON.parse(JSON.stringify(changes)) : null;

        // Snapshot prior monitor state before applying monitor changes so we can auto-revert in 15s
        let pendingRevertMons = null;
        let pendingRevertLive = null;
        if (sent && !isRevert && sent["__monitors"] && typeof sent["__monitors"] === "object") {
            let hasNonNull = false;
            const prevState = ({});
            const prevLive = ({});
            for (let mn in sent["__monitors"]) {
                if (sent["__monitors"][mn] !== null) hasNonNull = true;
                if (Object.prototype.hasOwnProperty.call(savedMonitors, mn)) {
                    prevState[mn] = JSON.parse(JSON.stringify(savedMonitors[mn]));
                } else {
                    prevState[mn] = null;
                    const lm = liveMonitorByName(mn);
                    if (lm) {
                        prevLive[mn] = {
                            width: lm.width, height: lm.height, refresh: lm.refresh,
                            x: lm.x, y: lm.y, scale: lm.scale, transform: lm.transform
                        };
                    }
                }
            }
            if (hasNonNull) {
                pendingRevertMons = prevState;
                pendingRevertLive = prevLive;
            }
        }

        const args = ["python3", engine, sent ? "set" : "get", compositor];
        if (sent) args.push(JSON.stringify(sent));
        busy = true;
        if (sent) {
            status = tr("busy");
            error = "";
        }
        const started = plugin.exec(args, (code, out) => {
            busy = false;
            if (code === -1 || code === 127) {
                error = tr("python3_missing");
                status = "";
                loaded = true;
                return;
            }
            let reply = null;
            try { reply = JSON.parse(out); } catch (e) {}
            if (!reply) {
                error = tr("failed") + " (python3: " + code + ")";
                status = "";
                loaded = true;
                return;
            }
            if (reply.supported && reply.supported.length) {
                // Avoid reassigning unchanged arrays so visiblePages / sidebar Repeater delegates are never torn down mid-click
                if (JSON.stringify(reply.supported) !== JSON.stringify(supported)) supported = reply.supported;
                values = reply.values || ({});
                baseValues = reply.base_values || reply.values || ({});
                changed = reply.changed || [];
                savedBinds = reply.binds || [];
                const nextBindActions = reply.bind_actions || [];
                if (JSON.stringify(nextBindActions) !== JSON.stringify(bindActions)) bindActions = nextBindActions;
                if (reply.can_unbind !== undefined) canUnbind = !!reply.can_unbind;
                if (reply.can_replace_bind !== undefined) canReplaceBind = !!reply.can_replace_bind;
                existingBinds = reply.existing_binds || [];
                const nextMonitors = reply.monitors || [];
                if (JSON.stringify(nextMonitors) !== JSON.stringify(monitors)) monitors = nextMonitors;
                savedMonitors = reply.saved_monitors || ({});
                if (page >= visiblePages.length) page = 0;
            }
            loaded = true;
            error = reply.error || "";
            if (sent && !reply.error) {
                // Remove only keys that match what was sent; preserve edits made while Applying…
                if (Object.prototype.hasOwnProperty.call(sent, "*")) {
                    draft = ({});
                    revertTimer.stop();
                    revertActive = false;
                } else if (!isRevert) {
                    const remaining = Object.assign({}, draft);
                    for (let k in sent) {
                        if (!Object.prototype.hasOwnProperty.call(remaining, k)) continue;
                        if (k === "__monitors" && typeof remaining[k] === "object" && remaining[k] !== null &&
                            typeof sent[k] === "object" && sent[k] !== null) {
                            const remMons = Object.assign({}, remaining[k]);
                            for (let m in sent[k]) {
                                if (Object.prototype.hasOwnProperty.call(remMons, m) &&
                                    JSON.stringify(remMons[m]) === JSON.stringify(sent[k][m])) {
                                    delete remMons[m];
                                }
                            }
                            if (Object.keys(remMons).length > 0) remaining[k] = remMons;
                            else delete remaining[k];
                        } else if (JSON.stringify(remaining[k]) === JSON.stringify(sent[k])) {
                            delete remaining[k];
                        }
                    }
                    draft = remaining;
                }
                if (isRevert) {
                    status = tr("mon_reverted");
                    fadeStatus.restart();
                } else if (pendingRevertMons) {
                    revertMonitorsPayload = pendingRevertMons;
                    revertLivePayload = pendingRevertLive;
                    revertSeconds = 15;
                    revertActive = true;
                    revertTimer.restart();
                    status = "";
                } else {
                    status = tr("saved");
                    fadeStatus.restart();
                }
            } else if (!sent) {
                status = "";
            }
        });
        if (!started) {
            busy = false;
            loaded = true;
            error = tr("perm_exec_missing");
        }
    }

    function ensureTabVisible(idx) {
        const itemY = idx * s(40);
        const itemH = s(36);
        const maxY = Math.max(0, tabFlick.contentHeight - tabFlick.height);
        if (itemY < tabFlick.contentY) {
            tabFlick.contentY = Math.max(0, itemY);
        } else if (itemY + itemH > tabFlick.contentY + tabFlick.height) {
            tabFlick.contentY = Math.min(maxY, itemY + itemH - tabFlick.height);
        }
    }

    property double _lastStepMs: 0

    function stepPage(delta) {
        if (visiblePages.length < 2) return;
        const now = Date.now();
        if (now - _lastStepMs < 30) return;
        _lastStepMs = now;
        if (searchQuery.length > 0) {
            searchQuery = "";
            searchBox.text = "";
        }
        const n = visiblePages.length;
        page = (page + delta + n) % n;
        ensureTabVisible(page);
    }

    readonly property bool tabNavEnabled: root.shown && root.visiblePages.length > 1 && !keybindsPane.recording && !root.textInputFocused

    Keys.onTabPressed: event => {
        if (!root.tabNavEnabled) return;
        root.stepPage((event.modifiers & Qt.ShiftModifier) ? -1 : 1);
        event.accepted = true;
    }
    Keys.onBacktabPressed: event => {
        if (!root.tabNavEnabled) return;
        root.stepPage(-1);
        event.accepted = true;
    }
    Keys.onPressed: event => {
        if (event.accepted || !root.tabNavEnabled) return;
        if (event.key === Qt.Key_Backtab) {
            root.stepPage(-1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Tab) {
            root.stepPage((event.modifiers & Qt.ShiftModifier) ? -1 : 1);
            event.accepted = true;
        }
    }

    Timer { id: fadeStatus; interval: 2600; onTriggered: root.status = "" }

    Timer {
        id: revertTimer
        interval: 1000
        repeat: true
        onTriggered: {
            if (root.revertSeconds <= 1) {
                root.revertMonitors();
            } else {
                root.revertSeconds -= 1;
            }
        }
    }

    Shortcut {
        sequence: "Tab"
        enabled: root.tabNavEnabled
        onActivated: root.stepPage(1)
        onActivatedAmbiguously: root.stepPage(1)
    }
    Shortcut {
        sequence: "Backtab"
        enabled: root.tabNavEnabled
        onActivated: root.stepPage(-1)
        onActivatedAmbiguously: root.stepPage(-1)
    }
    Shortcut {
        sequence: "Ctrl+S"
        enabled: root.shown && root.hasPending && !root.busy && !root.revertActive
        onActivated: root.applyDraft()
    }
    Shortcut {
        sequence: "Ctrl+Return"
        enabled: root.shown && root.hasPending && !root.busy && !root.revertActive
        onActivated: root.applyDraft()
    }
    Shortcut {
        sequence: "Return"
        enabled: root.shown && root.revertActive && !root.busy
        onActivated: root.keepMonitors()
    }
    Shortcut {
        sequence: "Enter"
        enabled: root.shown && root.revertActive && !root.busy
        onActivated: root.keepMonitors()
    }

    onShownChanged: {
        if (shown) {
            tabAnim.stop();
            tabOpacity = 1.0;
            tabSlide = 0.0;
            root.forceActiveFocus();
            Qt.callLater(() => { if (root.shown && !root.textInputFocused) root.forceActiveFocus(); });
            playIntro();
            if (!busy) call(null);
        } else {
            introAnim.stop();
            exitAnim.stop();
            tabAnim.stop();
        }
    }
    onPluginChanged: if (shown && !busy) call(null)
    Component.onCompleted: {
        if (shown) {
            root.forceActiveFocus();
            playIntro();
            if (!busy) call(null);
        }
    }

    onSearchQueryChanged: {
        searchScrollPage = -1;
        settingsList.positionViewAtBeginning();
    }

    onIsSearchingChanged: {
        searchScrollPage = -1;
        settingsList.positionViewAtBeginning();
        if (root.shown && root.loaded) {
            tabAnim.restart();
        }
    }

    onHighlightedPageChanged: {
        if (highlightedPage >= 0) {
            if (isSearching) {
                pageDir = highlightedPage >= prevHighlightedPage ? 1 : -1;
                if (root.shown && root.loaded && !settingsList.moving && !_updatingSearchScroll) {
                    tabAnim.restart();
                }
            }
            prevHighlightedPage = highlightedPage;
            ensureTabVisible(highlightedPage);
        }
    }

    onPageChanged: {
        const n = visiblePages.length;
        if (n > 1 && prevPage === n - 1 && page === 0) pageDir = 1;
        else if (n > 1 && prevPage === 0 && page === n - 1) pageDir = -1;
        else pageDir = page >= prevPage ? 1 : -1;
        prevPage = page;

        settingsList.positionViewAtBeginning();
        keybindsPane.positionViewAtBeginning();
        displayPane.positionViewAtBeginning();
        if (root.shown && root.loaded) {
            tabAnim.restart();
        }
    }

    Item {
        id: stageRoot
        anchors.fill: parent
        opacity: root.introMain
        scale: 0.965 + (0.035 * root.introMain)
        transformOrigin: Item.Center
        transform: Translate { y: root.s(14) * (1 - root.introMain) }
        readonly property Item glassBackdropItem: bgBlur

        Rectangle {
            id: popupCard
            anchors.fill: parent
            radius: root.theme ? root.theme.borderRadius : root.s(14)
            color: root.theme ? Qt.alpha(root.theme.base, root.elementOpacity) : "transparent"

            WallpaperBlur {
                id: bgBlur
                z: -2
                anchors.fill: parent
                radius: popupCard.radius
                surfaceEnabled: root.shown
            }

            // ---- Left Sidebar (surface0 on base) ----
            Rectangle {
                id: side
                x: root.s(14)
                y: root.s(14)
                width: root.s(196)
                height: parent.height - root.s(28)
                radius: root.theme ? root.theme.borderRadius : root.s(14)
                color: sideGlass.active ? "transparent" : (root.theme ? Qt.alpha(root.theme.surface0, root.elementOpacity) : "transparent")
                opacity: root.introSide
                transform: Translate { x: -root.s(8) * (1 - root.introSide) }

                GlassFill {
                    id: sideGlass
                    z: -1
                    anchors.fill: parent
                    radius: parent.radius
                    tintColor: root.theme ? root.theme.surface0 : "#313244"
                    tintAmount: 0.25
                }

                PluginText {
                    x: root.s(16)
                    y: root.s(14)
                    text: root.tr("name")
                    font.pixelSize: root.s(17)
                    font.bold: true
                }

                Rectangle {
                    x: root.s(16)
                    y: root.s(41)
                    width: compLabel.implicitWidth + root.s(14)
                    height: root.s(20)
                    radius: root.s(6)
                    color: root.theme ? root.theme.surface1 : "transparent"
                    PluginText {
                        id: compLabel
                        anchors.centerIn: parent
                        textFormat: Text.PlainText
                        text: root.compositor
                        color: root.theme ? root.theme.mauve : "transparent"
                        font.pixelSize: root.s(11)
                        font.bold: true
                    }
                }

                Flickable {
                    id: tabFlick
                    property bool wheelScrolling: false
                    x: root.s(8)
                    y: root.s(72)
                    width: side.width - root.s(16)
                    height: side.height - y - (resetBtn.visible ? (resetBtn.height + root.s(16)) : root.s(10))
                    contentHeight: root.visiblePages.length * root.s(40)
                    clip: true
                    interactive: false
                    boundsBehavior: Flickable.StopAtBounds
                    Behavior on contentY {
                        enabled: !sideVBar.pressed
                        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }
                    Timer {
                        id: sideWheelHide
                        interval: 700
                        onTriggered: tabFlick.wheelScrolling = false
                    }
                    WheelHandler {
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        onWheel: event => {
                            const maxY = Math.max(0, tabFlick.contentHeight - tabFlick.height);
                            if (maxY <= 0) return;
                            const step = event.pixelDelta.y !== 0
                                ? -event.pixelDelta.y
                                : -(event.angleDelta.y / 120) * root.s(56);
                            tabFlick.contentY = Math.max(0, Math.min(maxY, tabFlick.contentY + step));
                            tabFlick.wheelScrolling = true;
                            sideWheelHide.restart();
                            event.accepted = true;
                        }
                    }
                    ScrollBar.vertical: StyledScrollBar {
                        id: sideVBar
                        visible: size < 1.0
                        policy: ScrollBar.AsNeeded
                        barWidth: root.s(3)
                        barColor: root.theme ? root.theme.surface2 : "transparent"
                        opacity: (tabFlick.wheelScrolling || hovered || pressed) ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 160 } }
                    }

                    Rectangle {
                        x: 0
                        y: Math.max(0, root.highlightedPage) * root.s(40)
                        width: tabFlick.width - (sideVBar.size < 1.0 ? root.s(6) : 0)
                        height: root.s(36)
                        radius: root.theme ? Math.min(root.s(10), root.theme.borderRadius) : root.s(10)
                        color: root.theme ? root.theme.mauve : "transparent"
                        visible: root.visiblePages.length > 0
                        opacity: root.highlightedPage >= 0 ? 1 : 0
                        Behavior on y { NumberAnimation { duration: 280; easing.type: Easing.OutBack; easing.overshoot: 0.55 } }
                        Behavior on opacity { NumberAnimation { duration: 150 } }
                    }

                    Repeater {
                        model: root.visiblePages
                        Item {
                            id: tab
                            required property var modelData
                            required property int index
                            readonly property bool active: root.highlightedPage === index
                            readonly property bool searchMuted: root.isSearching && root.searchMatchedPages.indexOf(index) < 0
                            readonly property color ink: !root.theme ? "transparent" : (active ? root.theme.crust : root.theme.text)
                            readonly property bool dirty: root.pageHasPending(modelData)

                            x: 0
                            y: index * root.s(40)
                            width: tabFlick.width - (sideVBar.size < 1.0 ? root.s(6) : 0)
                            height: root.s(36)
                            opacity: searchMuted ? 0.45 : 1.0
                            Behavior on opacity { NumberAnimation { duration: 180 } }

                            // Scale only visuals, never the hit-test MouseArea
                            Item {
                                anchors.fill: parent
                                scale: press.pressed ? 0.97 : 1
                                Behavior on scale { NumberAnimation { duration: 100 } }

                                Rectangle {
                                    anchors.fill: parent
                                    radius: root.theme ? Math.min(root.s(10), root.theme.borderRadius) : root.s(10)
                                    color: root.theme ? ((!tab.active && press.containsMouse) ? root.theme.surface1 : "transparent") : "transparent"
                                    Behavior on color { ColorAnimation { duration: 150 } }
                                }

                                PluginIcon {
                                    x: root.s(11)
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: tab.modelData.icon
                                    color: tab.ink
                                    font.pixelSize: root.s(15)
                                    Behavior on color { ColorAnimation { duration: 180 } }
                                }

                                PluginText {
                                    x: root.s(36)
                                    width: parent.width - root.s(50)
                                    elide: Text.ElideRight
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.tr(tab.modelData.key)
                                    color: tab.ink
                                    font.pixelSize: root.s(12.5)
                                    font.bold: tab.active
                                    Behavior on color { ColorAnimation { duration: 180 } }
                                }

                                Rectangle {
                                    anchors.right: parent.right
                                    anchors.rightMargin: root.s(9)
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: root.s(6)
                                    height: width
                                    radius: width / 2
                                    color: tab.active
                                        ? (root.theme ? root.theme.crust : "transparent")
                                        : (root.theme ? root.theme.peach : "transparent")
                                    scale: tab.dirty ? 1 : 0
                                    Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }
                                }
                            }

                            MouseArea {
                                id: press
                                anchors.fill: parent
                                hoverEnabled: true
                                preventStealing: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    root.searchQuery = "";
                                    searchBox.text = "";
                                    root.page = tab.index;
                                    root.ensureTabVisible(tab.index);
                                    root.forceActiveFocus();
                                }
                            }
                        }
                    }
                }

                // Reset all (SDK PluginButton, requires second click)
                PluginButton {
                    id: resetBtn
                    property bool armed: false
                    x: root.s(8)
                    y: parent.height - height - root.s(8)
                    width: parent.width - root.s(16)
                    implicitHeight: Math.round(root.s(34))
                    visible: root.changed.length > 0 || root.savedBinds.length > 0 || Object.keys(root.savedMonitors).length > 0
                    text: root.tr(armed ? "again" : "reset")
                    accentColor: !root.theme ? "transparent" : (armed ? root.theme.red : root.theme.surface1)
                    textColor: !root.theme ? "transparent" : (armed ? root.theme.crust : root.theme.text)
                    onClicked: {
                        if (!armed) { armed = true; disarm.restart(); return; }
                        armed = false;
                        root.call({ "*": null });
                    }
                    Timer { id: disarm; interval: 2500; onTriggered: resetBtn.armed = false }
                }
            }

            // ---- Right Main Content Pane ----
            Item {
                id: mainPane
                x: side.x + side.width + root.s(14)
                y: root.s(14)
                width: parent.width - x - root.s(14)
                height: parent.height - root.s(28)
                opacity: root.introContent
                transform: Translate { y: root.s(10) * (1 - root.introContent) }

                // Search bar (SDK PluginInput, surface0 on popup base, no border)
                PluginInput {
                    id: searchBox
                    visible: !root.revertActive
                    x: 0
                    y: 0
                    width: parent.width
                    implicitHeight: Math.round(root.s(36))
                    plugin: root.plugin
                    leadingIcon: "󰍉"
                    showClearButton: true
                    placeholderText: root.tr("search_placeholder")
                    baseColor: root.theme ? Qt.alpha(root.theme.surface0, root.elementOpacity) : "transparent"
                    borderColor: "transparent"
                    onTextEdited: t => root.searchQuery = t
                    onCleared: root.searchQuery = ""
                }

                // 15-second display confirmation banner at the TOP (stays reachable even at high display scale; Enter keeps, Escape reverts)
                Rectangle {
                    id: revertBanner
                    visible: root.revertActive
                    x: 0
                    y: 0
                    width: parent.width
                    height: root.s(44)
                    radius: root.theme ? root.theme.borderRadius : root.s(12)
                    color: root.theme ? root.theme.surface1 : "transparent"

                    PluginText {
                        x: root.s(14)
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - revertActions.width - root.s(30)
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        text: root.tr("mon_keep_prompt").replace("{s}", String(root.revertSeconds))
                        color: root.theme ? root.theme.peach : "transparent"
                        font.pixelSize: root.s(12)
                        font.bold: true
                    }

                    Row {
                        id: revertActions
                        anchors.right: parent.right
                        anchors.rightMargin: root.s(8)
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: root.s(8)

                        PluginButton {
                            enabled: !root.busy
                            implicitHeight: Math.round(root.s(30))
                            text: root.tr("mon_revert_btn")
                            accentColor: root.theme ? root.theme.surface2 : "transparent"
                            textColor: root.theme ? root.theme.text : "transparent"
                            onClicked: root.revertMonitors()
                        }

                        PluginButton {
                            enabled: !root.busy
                            implicitHeight: Math.round(root.s(30))
                            text: root.tr("mon_keep_btn")
                            accentColor: root.theme ? root.theme.mauve : "transparent"
                            textColor: root.theme ? root.theme.crust : "transparent"
                            onClicked: root.keepMonitors()
                        }
                    }
                }

                // Clipped tab viewport with smooth directional transition
                Item {
                    id: tabViewport
                    x: 0
                    y: (root.revertActive ? revertBanner.height : searchBox.height) + root.s(10)
                    width: parent.width
                    height: parent.height - y - footer.height - root.s(10)
                    clip: true

                    Item {
                        id: tabStage
                        anchors.fill: parent
                        opacity: root.tabOpacity
                        scale: 1.0 - (0.014 * root.tabSlide)
                        transformOrigin: Item.Center
                        transform: Translate { y: root.pageDir * root.s(16) * root.tabSlide }

                        // Virtualized settings ListView (only instantiates visible rows for instant tab switches)
                        ListView {
                            id: settingsList
                            visible: (!root.onKeybindsPage && !root.onDisplayPage) || root.isSearching
                            anchors.fill: parent
                            spacing: root.s(7)
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            cacheBuffer: root.s(220)
                            bottomMargin: root.s(6)
                            model: root.displayedRows
                            onContentYChanged: {
                                if (!root.isSearching || !root.displayedRows.length) return;
                                const idx = indexAt(root.s(8), contentY + root.s(12));
                                if (idx >= 0 && idx < root.displayedRows.length) {
                                    const pi = root.displayedRows[idx].pageIndex;
                                    if (pi !== undefined && pi !== root.searchScrollPage) {
                                        root._updatingSearchScroll = true;
                                        root.searchScrollPage = pi;
                                        root._updatingSearchScroll = false;
                                    }
                                }
                            }
                            ScrollBar.vertical: StyledScrollBar {
                                id: settingsVBar
                                visible: size < 1.0
                                policy: ScrollBar.AsNeeded
                                hoveredActive: true
                                hoverEnabled: true
                                leftPadding: root.s(4)
                                rightPadding: root.s(1)
                                barWidth: (pressed || hovered) ? root.s(6) : root.s(5)
                                barColor: !root.theme ? "transparent"
                                    : (pressed ? root.theme.mauve : (hovered ? root.theme.overlay0 : root.theme.surface2))
                                Behavior on barWidth { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                                Behavior on barColor { ColorAnimation { duration: 120 } }
                            }
                            delegate: SettingRow {
                                required property var modelData
                                width: settingsList.width - (settingsVBar.size < 1.0 ? root.s(12) : 0)
                                plugin: root.plugin
                                spec: modelData
                                value: (modelData.type === "header" || modelData.type === "jump") ? undefined : root.effectiveValue(modelData.key)
                                changed: (modelData.type === "header" || modelData.type === "jump") ? false : root.isRowChanged(modelData.key)
                                pending: (modelData.type === "header" || modelData.type === "jump") ? false : root.isRowPending(modelData.key)
                                onEdited: v => root.stage(modelData.key, v)
                                onCleared: root.clearRow(modelData.key)
                                onJumped: if (modelData.targetKey) root.jumpToPageKey(modelData.targetKey)
                            }
                        }

                        DisplayPane {
                            id: displayPane
                            visible: root.onDisplayPage && !root.isSearching
                            anchors.fill: parent
                            plugin: root.plugin
                            monitors: root.monitors
                            savedMonitors: root.savedMonitors
                            draftMonitors: root.draftMonitors
                            onMonitorEdited: (name, cfg) => root.stageMonitor(name, cfg)
                            onMonitorCleared: name => root.clearMonitor(name)
                        }

                        KeybindsPane {
                            id: keybindsPane
                            visible: root.onKeybindsPage
                            anchors.fill: parent
                            plugin: root.plugin
                            binds: root.effectiveBinds
                            bindActions: root.bindActions
                            canUnbind: root.canUnbind
                            canReplaceBind: root.canReplaceBind
                            existingBinds: root.existingBinds
                            searchQuery: root.searchQuery
                            pending: Object.prototype.hasOwnProperty.call(root.draft, "__binds")
                            onBindsEdited: next => root.stageBinds(next)
                        }

                        PluginText {
                            anchors.centerIn: parent
                            width: parent.width - root.s(32)
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            textFormat: Text.PlainText
                            visible: root.loaded && root.visiblePages.length === 0
                            text: root.error ? root.error : root.tr("nosupport")
                            color: root.error && root.theme ? root.theme.red : (root.theme ? root.theme.subtext0 : "transparent")
                        }

                        PluginText {
                            anchors.centerIn: parent
                            visible: root.loaded && root.visiblePages.length > 0 && root.isSearching && root.displayedRows.length === 0
                            text: root.tr("no_results")
                            color: root.theme ? root.theme.subtext0 : "transparent"
                        }
                    }
                }

                // ---- Bottom Action Bar (surface0 on base, SDK PluginButtons inside) ----
                Rectangle {
                    id: footer
                    x: 0
                    y: parent.height - height
                    width: parent.width
                    height: root.s(48)
                    radius: root.theme ? root.theme.borderRadius : root.s(12)
                    color: footerGlass.active ? "transparent" : (root.theme ? Qt.alpha(root.theme.surface0, root.elementOpacity) : "transparent")

                    GlassFill {
                        id: footerGlass
                        z: -1
                        anchors.fill: parent
                        radius: parent.radius
                        tintColor: root.theme ? root.theme.surface0 : "#313244"
                        tintAmount: 0.25
                    }

                    PluginText {
                        x: root.s(14)
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - actionsRow.width - root.s(36)
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        text: {
                            if (root.error) return root.tr("failed") + ": " + root.error.replace(/\s+/g, " ");
                            if (root.busy) return root.tr("busy");
                            if (root.hasPending) return root.tr("pending_changes").replace("{n}", String(root.pendingCount));
                            return root.status;
                        }
                        color: {
                            if (!root.theme) return "transparent";
                            if (root.error) return root.theme.red;
                            if (root.busy) return root.theme.subtext0;
                            if (root.hasPending) return root.theme.peach;
                            return root.theme.green;
                        }
                        font.pixelSize: root.s(11.5)
                        opacity: text ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 200 } }
                        Behavior on color { ColorAnimation { duration: 180 } }
                    }

                    Row {
                        id: actionsRow
                        anchors.right: parent.right
                        anchors.rightMargin: root.s(8)
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: root.s(8)

                        PluginButton {
                            visible: root.hasPending && !root.busy && !root.revertActive
                            implicitHeight: Math.round(root.s(32))
                            text: root.tr("discard")
                            accentColor: root.theme ? root.theme.surface1 : "transparent"
                            textColor: root.theme ? root.theme.text : "transparent"
                            onClicked: root.discardDraft()
                        }

                        PluginButton {
                            id: applyBtn
                            readonly property bool active: root.hasPending && !root.busy && !root.revertActive
                            implicitHeight: Math.round(root.s(32))
                            enabled: active
                            opacity: active || root.busy ? 1.0 : 0.55
                            text: {
                                if (root.busy) return root.tr("busy");
                                if (root.hasPending) return root.tr("apply") + " (" + root.pendingCount + ")";
                                return root.tr("apply");
                            }
                            accentColor: !root.theme ? "transparent" : (active ? root.theme.mauve : root.theme.surface1)
                            textColor: !root.theme ? "transparent" : (active ? root.theme.crust : root.theme.subtext0)
                            onClicked: root.applyDraft()
                        }
                    }
                }
            }
        }
    }
}
