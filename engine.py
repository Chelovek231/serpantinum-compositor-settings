#!/usr/bin/env python3
"""Reads and writes compositor settings. User configs get one include line; values live in our own file."""
import json
import math
import os
import re
import shlex
import shutil
import subprocess
import sys
from pathlib import Path

CONF = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
NAME = "serpantinum-compositor"

# key: (type, ...)
#   (bool,)
#   (int, min, max)
#   (float, min, max)
#   (str,)
#   ("color",)
#   ("enum", (allowed_values...))
KEYS = {
    # --- Windows & Appearance ---
    "gaps_in": (int, 0, 80),
    "gaps_out": (int, 0, 120),
    "float_gaps": (int, -1, 100),
    "gaps_workspaces": (int, 0, 100),
    "smart_gaps": (bool,),
    "sway_smart_gaps": ("enum", ("off", "on", "inverse_outer")),
    "border": (int, 0, 20),
    "border_part_of_window": (bool,),
    "no_border_when_single": (bool,),
    "sway_smart_borders": ("enum", ("off", "on", "no_gaps")),
    "sway_hide_edge_borders": ("enum", ("none", "vertical", "horizontal", "both", "smart", "smart_no_gaps")),
    "resize_on_border": (bool,),
    "extend_border_grab_area": (int, 0, 100),
    "hover_icon_on_border": (bool,),
    "resize_corner": (int, 0, 4),
    "radius": (int, 0, 40),
    "rounding_power": (float, 1.0, 10.0),
    "no_radius_when_single": (bool,),
    "active_opacity": (float, 0.1, 1.0),
    "inactive_opacity": (float, 0.1, 1.0),
    "fullscreen_opacity": (float, 0.1, 1.0),
    "dim_inactive": (bool,),
    "dim_strength": (float, 0.0, 1.0),
    "dim_modal": (bool,),
    "dim_special": (float, 0.0, 1.0),
    "dim_around": (float, 0.0, 1.0),
    "snap_enabled": (bool,),
    "snap_window_gap": (int, 0, 100),
    "snap_monitor_gap": (int, 0, 100),
    "snap_border_overlap": (bool,),
    "snap_respect_gaps": (bool,),
    "focus_ring": (bool,),
    "focus_ring_width": (int, 1, 20),
    "focus_ring_active_color": ("color",),
    "focus_ring_inactive_color": ("color",),
    "col_active_border": ("color",),
    "col_inactive_border": ("color",),
    "col_urgent_border": ("color",),
    "background_color": ("color",),
    "title_bar_mode": ("enum", ("off", "on", "negotiated", "forced")),
    "title_bar_height": (int, 16, 64),
    "title_align": ("enum", ("left", "center", "right")),
    "title_bar_button_position": ("enum", ("right", "left")),
    "title_bar_button_glyph": ("enum", ("hover", "always", "never")),
    "title_bar_button_background": (bool,),
    "sway_titlebar_border": (int, 0, 10),

    # --- Layout ---
    "hypr_layout": ("enum", ("dwindle", "master", "scrolling", "monocle")),
    "umbriel_layout": ("enum", ("scrolling", "dwindle", "master", "stacking")),
    "umbriel_client_maximize": ("enum", ("column", "edges")),
    "umbriel_stacking_drop_zones": (bool,),
    "sway_default_orientation": ("enum", ("auto", "horizontal", "vertical")),
    "sway_workspace_layout": ("enum", ("default", "stacking", "tabbed")),
    "sway_tiling_drag": ("enum", ("enable", "disable", "titlebar", "modifier")),
    "single_window_aspect_tolerance": (float, 0.0, 1.0),
    # Dwindle
    "dwindle_force_split": (int, 0, 2),
    "dwindle_preserve_split": (bool,),
    "dwindle_smart_split": (bool,),
    "dwindle_smart_resizing": (bool,),
    "dwindle_permanent_direction_override": (bool,),
    "dwindle_special_scale_factor": (float, 0.1, 1.0),
    "dwindle_split_width_multiplier": (float, 0.2, 3.0),
    "dwindle_use_active_for_splits": (bool,),
    "dwindle_default_split_ratio": (float, 0.15, 1.85),
    "dwindle_split_bias": (int, 0, 1),
    "dwindle_precise_mouse_move": (bool,),
    "mango_dwindle_drop_simple_split": (bool,),
    "mango_dwindle_manual_split": (bool,),
    # Master
    "master_mfact": (float, 0.1, 0.9),
    "master_new_status": ("enum", ("slave", "master", "inherit")),
    "master_new_on_top": (bool,),
    "master_new_on_active": ("enum", ("none", "before", "after")),
    "master_orientation": ("enum", ("left", "right", "top", "bottom", "center")),
    "master_allow_small_split": (bool,),
    "master_special_scale_factor": (float, 0.1, 1.0),
    "master_slave_count_center": (int, 0, 10),
    "master_center_fallback": ("enum", ("left", "right", "top", "bottom")),
    "master_center_ignores_reserved": (bool,),
    "master_smart_resizing": (bool,),
    "master_drop_at_cursor": (bool,),
    "master_always_keep_position": (bool,),
    "master_focus_master_on_close": (bool,),
    "mango_default_master_count": (int, 1, 5),
    "mango_tag_num": (int, 1, 20),
    # Scrolling
    "scrolling_column_width": (float, 0.15, 1.0),
    "scrolling_fullscreen_on_one": (bool,),
    "scrolling_focus_fit_method": (int, 0, 1),
    "scrolling_follow_focus": (int, 0, 2),
    "scrolling_follow_min_visible": (float, 0.0, 1.0),
    "scrolling_explicit_widths": (str,),
    "scrolling_direction": ("enum", ("right", "left", "down", "up")),
    "scrolling_wrap_focus": (bool,),
    "scrolling_wrap_swapcol": (bool,),
    "niri_center_focused_column": ("enum", ("never", "always", "on-overflow")),
    "niri_always_center_single": (bool,),
    "niri_empty_ws_above_first": (bool,),
    "niri_default_column_display": ("enum", ("normal", "tabbed")),
    "niri_strut_top": (int, 0, 200),
    "niri_strut_bottom": (int, 0, 200),
    "niri_strut_left": (int, 0, 200),
    "niri_strut_right": (int, 0, 200),
    "mango_scroller_structs": (int, 0, 200),
    "mango_scroller_focus_center": (bool,),
    "mango_scroller_prefer_center": (bool,),
    "mango_edge_scroller_pointer_focus": (bool,),
    "mango_scroller_single_prop": (float, 0.1, 1.0),
    # Monocle / Deck / Scratchpad
    "mango_monocle_tab_mode": (bool,),
    "mango_monocle_no_border": (bool,),
    "mango_monocle_no_gap": (bool,),
    "mango_monocle_no_radius": (bool,),
    "mango_deck_tab_mode": (bool,),
    "mango_scratchpad_width": (float, 0.2, 1.0),
    "mango_scratchpad_height": (float, 0.2, 1.0),

    # --- Blur & Glass ---
    "blur": (bool,),
    "blur_size": (int, 1, 40),
    "blur_passes": (int, 1, 8),
    "blur_variant": (int, 0, 10),
    "blur_new_optimizations": (bool,),
    "blur_ignore_opacity": (bool,),
    "blur_xray": (bool,),
    "blur_proportional": (bool,),
    "blur_layer": (bool,),
    "blur_special": (bool,),
    "blur_popups": (bool,),
    "blur_popups_ignorealpha": (float, 0.0, 1.0),
    "blur_input_methods": (bool,),
    "blur_input_methods_ignorealpha": (float, 0.0, 1.0),
    "blur_client_requests": (bool,),
    "blur_noise": (float, 0.0, 1.0),
    "blur_contrast": (float, 0.0, 2.0),
    "blur_brightness": (float, 0.0, 2.0),
    "blur_vibrancy": (float, 0.0, 1.0),
    "blur_vibrancy_darkness": (float, 0.0, 1.0),
    "blur_saturation": (float, 0.0, 2.0),
    "blur_glass_refraction": (int, 0, 20),
    "blur_glass_size": (int, 4, 256),
    "blur_glass_roughness": (float, 0.0, 1.0),
    "blur_acrylic_refraction": (int, 0, 48),
    "blur_acrylic_bulb": (int, 4, 256),
    "blur_acrylic_clarity": (float, 0.0, 1.0),
    "blur_acrylic_aberration": (float, 0.0, 0.25),
    "blur_acrylic_tint": ("color",),
    "blur_aurora_speed": (float, 0.0, 10.0),
    "blur_aurora_intensity": (float, 0.0, 1.0),
    "blur_haze_intensity": (float, 0.0, 1.0),
    "blur_haze_iridescence": (float, 0.0, 1.0),
    "blur_ripple_strength": (int, 0, 32),
    "blur_ripple_radius": (int, 1, 1000),
    "blur_ripple_duration": (float, 0.1, 5.0),
    "blur_water_strength": (int, 0, 32),
    "blur_water_speed": (float, 0.0, 10.0),

    # --- Effects & Shadows ---
    "shadows": (bool,),
    "shadow_range": (int, 0, 100),
    "shadow_spread": (int, 0, 60),
    "shadow_render_power": (int, 1, 4),
    "shadow_sharp": (bool,),
    "shadow_scale": (float, 0.1, 2.0),
    "shadow_color": ("color",),
    "shadow_color_inactive": ("color",),
    "shadow_offset_x": (int, -50, 50),
    "shadow_offset_y": (int, -50, 50),
    "shadow_only_floating": (bool,),
    "layer_shadows": (bool,),
    "shadow_draw_behind": (bool,),
    "glow": (bool,),
    "glow_range": (int, 0, 100),
    "glow_render_power": (int, 1, 4),
    "glow_color": ("color",),
    "glow_color_inactive": ("color",),
    "motion_blur": (bool,),
    "motion_blur_samples": (int, 1, 64),
    "wobble": (bool,),
    "wobble_mesh": (int, 2, 32),
    "wobble_stiffness": (float, 10.0, 1000.0),
    "wobble_damping": (float, 1.0, 100.0),
    "wobble_mass": (float, 0.1, 10.0),
    "wobble_intensity": (float, 0.0, 2.0),
    "screen_shader": (str,),

    # --- Animations ---
    "animations": (bool,),
    "workspace_wraparound": (bool,),
    "animate_manual_resizes": (bool,),
    "animate_mouse_windowdragging": (bool,),
    "niri_anim_slowdown": (float, 0.1, 5.0),
    "umbriel_anim_duration": (int, 50, 1500),
    "umbriel_anim_curve": (str,),
    "umbriel_anim_win_in_scale": (float, 0.1, 1.0),
    "umbriel_anim_win_out_scale": (float, 0.1, 1.0),
    "mango_layer_animations": (bool,),
    "mango_anim_type_open": ("enum", ("slide", "zoom")),
    "mango_anim_type_close": ("enum", ("slide", "zoom")),
    "mango_anim_fade_in": (bool,),
    "mango_anim_fade_out": (bool,),
    "mango_tag_anim_dir": (int, 0, 1),
    "mango_zoom_initial_ratio": (float, 0.1, 1.0),
    "mango_zoom_end_ratio": (float, 0.1, 1.0),
    "mango_anim_dur_open": (int, 0, 2000),
    "mango_anim_dur_close": (int, 0, 2000),
    "mango_anim_dur_move": (int, 0, 2000),
    "mango_anim_dur_tag": (int, 0, 2000),
    "mango_anim_dur_focus": (int, 0, 2000),

    # --- Groups & Tabs ---
    "group_auto_group": (bool,),
    "group_insert_after_current": (bool,),
    "group_focus_removed_window": (bool,),
    "group_merge_on_drag": (bool,),
    "group_merge_on_groupbar": (bool,),
    "group_drag_into_group": (int, 0, 2),
    "group_on_movetoworkspace": (bool,),
    "groupbar_enabled": (bool,),
    "groupbar_disable_when_only": (bool,),
    "groupbar_height": (int, 1, 64),
    "groupbar_font_size": (int, 4, 40),
    "groupbar_font_family": (str,),
    "groupbar_gradients": (bool,),
    "groupbar_stacked": (bool,),
    "groupbar_render_titles": (bool,),
    "groupbar_scrolling": (bool,),
    "groupbar_middle_click_close": (bool,),
    "groupbar_rounding": (int, 0, 40),
    "groupbar_indicator_height": (int, 0, 32),
    "groupbar_indicator_gap": (int, 0, 32),
    "groupbar_gaps_in": (int, 0, 20),
    "groupbar_gaps_out": (int, 0, 20),
    "groupbar_keep_upper_gap": (bool,),
    "groupbar_blur": (bool,),
    "groupbar_col_active": ("color",),
    "groupbar_col_inactive": ("color",),
    "niri_tab_indicator": (bool,),
    "niri_tab_hide_single": (bool,),
    "niri_tab_place_within": (bool,),
    "niri_tab_position": ("enum", ("left", "right", "top", "bottom")),
    "niri_tab_width": (int, 1, 30),
    "niri_tab_gap": (int, 0, 30),
    "niri_tab_gaps_between": (int, 0, 20),
    "niri_tab_corner_radius": (int, 0, 20),

    # --- Overview & Workspaces ---
    "niri_overview_zoom": (float, 0.1, 1.0),
    "niri_overview_backdrop": ("color",),
    "niri_hotkey_overlay_skip": (bool,),
    "mango_enable_hotarea": (bool,),
    "mango_hotarea_size": (int, 1, 50),
    "mango_hotarea_disable_fs": (bool,),
    "mango_overview_gap_inner": (int, 0, 60),
    "mango_overview_gap_outer": (int, 0, 100),
    "mango_ws_overview_border": (int, 0, 20),
    "mango_ws_overview_gap": (int, 0, 40),
    "mango_ws_overview_scroll_dir": ("enum", ("vertical", "horizontal")),
    "mango_ws_overview_unfocused_dim": (float, 0.0, 1.0),
    "workspace_back_and_forth": (int, 0, 2),
    "sway_ws_back_and_forth": (bool,),
    "hide_special_on_ws_change": (bool,),
    "allow_workspace_cycles": (bool,),
    "workspace_center_on": (int, 0, 1),
    "focus_preferred_method": (int, 0, 1),
    "movefocus_cycles_fullscreen": (bool,),
    "movefocus_cycles_groupfirst": (bool,),
    "window_dir_monitor_fallback": (bool,),
    "allow_pin_fullscreen": (bool,),
    "drag_threshold": (int, 0, 100),
    "drag_center_window": (bool,),
    "pass_mouse_when_bound": (bool,),
    "scroll_event_delay": (int, 0, 2000),
    "disable_keybind_grabbing": (bool,),
    "sway_focus_wrapping": ("enum", ("yes", "no", "force", "workspace")),
    "sway_focus_on_activation": ("enum", ("smart", "urgent", "focus", "none")),
    "sway_popup_during_fs": ("enum", ("smart", "ignore", "leave_fullscreen")),
    "sway_show_marks": (bool,),

    # --- Keyboard ---
    "kb_layout": (str,),
    "kb_variant": (str,),
    "kb_model": (str,),
    "kb_options": (str,),
    "kb_rules": (str,),
    "repeat_rate": (int, 1, 120),
    "repeat_delay": (int, 100, 2000),
    "numlock_by_default": (bool,),
    "sway_capslock": (bool,),
    "resolve_binds_by_sym": (bool,),
    "niri_track_layout": ("enum", ("global", "window")),

    # --- Mouse & Focus ---
    "mouse_speed": (float, -1.0, 1.0),
    "mouse_flat": (bool,),
    "force_no_accel": (bool,),
    "mouse_natural": (bool,),
    "mouse_left_handed": (bool,),
    "mouse_middle_emulation": (bool,),
    "scroll_factor": (float, 0.1, 10.0),
    "scroll_method": ("enum", ("2fg", "edge", "on_button_down", "no_scroll")),
    "scroll_button": (int, 0, 300),
    "scroll_button_lock": (bool,),
    "input_rotation": (int, 0, 359),
    "emulate_discrete_scroll": (int, 0, 2),
    "off_window_axis_events": (int, 0, 3),
    "follow_mouse": (bool,),
    "follow_mouse_threshold": (int, 0, 500),
    "follow_mouse_shrink": (int, 0, 100),
    "mouse_refocus": (bool,),
    "focus_on_close": (int, 0, 2),
    "float_switch_override_focus": (int, 0, 2),
    "swallow_focus_click": (bool,),
    "no_focus_fallback": (bool,),
    "special_fallthrough": (bool,),
    "focus_on_activate": (bool,),
    "mouse_move_focuses_monitor": (bool,),
    "always_follow_on_dnd": (bool,),
    "umbriel_hover_raises": (bool,),
    "umbriel_hover_raise_delay": (int, 0, 3000),
    "umbriel_refocus_raises": (bool,),
    "mango_focus_cross_monitor": (bool,),
    "mango_focus_cross_tag": (bool,),
    "mango_drag_tile_to_tile": (bool,),

    # --- Touchpad & Gestures ---
    "tp_disable": (bool,),
    "tp_tap": (bool,),
    "tp_tap_and_drag": (bool,),
    "tp_drag_lock": (bool,),
    "tp_natural": (bool,),
    "tp_dwt": (bool,),
    "tp_dwtp": (bool,),
    "tp_scroll_factor": (float, 0.1, 10.0),
    "tp_clickfinger": (bool,),
    "tp_middle_emulation": (bool,),
    "tp_tap_button_map": ("enum", ("lrm", "lmr")),
    "tp_left_handed": (bool,),
    "tp_flip_x": (bool,),
    "tp_flip_y": (bool,),
    "tp_drag_3fg": (int, 0, 2),
    "tp_disabled_on_ext_mouse": (bool,),
    "tp_accel_speed": (float, -1.0, 1.0),
    "tp_flat": (bool,),
    "gesture_swipe_distance": (int, 50, 1500),
    "gesture_swipe_invert": (bool,),
    "gesture_swipe_touch": (bool,),
    "gesture_swipe_touch_invert": (bool,),
    "gesture_swipe_min_speed": (int, 0, 200),
    "gesture_swipe_cancel_ratio": (float, 0.0, 1.0),
    "gesture_swipe_create_new": (bool,),
    "gesture_swipe_dir_lock": (bool,),
    "gesture_swipe_dir_lock_thresh": (int, 0, 200),
    "gesture_swipe_forever": (bool,),
    "gesture_swipe_use_r": (bool,),
    "gesture_close_timeout": (int, 100, 2000),
    "gesture_scroll_snap_grid": (bool,),
    "gesture_scroll_snap_cursor": (bool,),
    "mango_swipe_min_threshold": (int, 1, 100),

    # --- Cursor ---
    "cursor_theme": (str,),
    "cursor_size": (int, 8, 96),
    "cursor_invisible": (bool,),
    "cursor_inactive_timeout": (int, 0, 120),
    "cursor_hide_on_key_press": (bool,),
    "cursor_hide_on_touch": (bool,),
    "cursor_hide_on_tablet": (bool,),
    "cursor_no_warps": (bool,),
    "warp_mouse_to_focus": (bool,),
    "sway_mouse_warping": ("enum", ("output", "container", "none")),
    "cursor_persistent_warps": (bool,),
    "cursor_warp_on_ws": (int, 0, 2),
    "cursor_warp_on_mon": (int, -1, 2),
    "cursor_warp_on_special": (int, 0, 2),
    "cursor_no_hw": (int, 0, 2),
    "cursor_no_break_fs_vrr": (int, 0, 2),
    "cursor_min_refresh_rate": (int, 10, 360),
    "cursor_hotspot_padding": (int, 0, 20),
    "cursor_zoom_factor": (float, 1.0, 10.0),
    "cursor_zoom_rigid": (bool,),
    "cursor_zoom_disable_aa": (bool,),
    "cursor_zoom_detached": (bool,),
    "cursor_enable_hyprcursor": (bool,),
    "cursor_sync_gsettings": (bool,),
    "cursor_default_monitor": (str,),

    # --- Render, XWayland & System ---
    "vrr": (int, 0, 3),
    "allow_tearing": (bool,),
    "direct_scanout": (int, 0, 2),
    "cm_enabled": (bool,),
    "cm_auto_hdr": (int, 0, 2),
    "cm_sdr_eotf": ("enum", ("default", "srgb", "gamma22")),
    "send_content_type": (bool,),
    "new_render_scheduling": (bool,),
    "async_commit": (bool,),
    "non_shader_cm": (int, 0, 3),
    "use_fp16": (int, 0, 2),
    "expand_undersized": (bool,),
    "xp_mode": (bool,),
    "ctm_animation": (int, 0, 2),
    "nvidia_anti_flicker": (bool,),
    "vfr": (bool,),
    "damage_tracking": (int, 0, 2),
    "render_unfocused_fps": (int, 1, 120),
    "prefer_hdr": (int, 0, 2),
    "xwayland_enabled": (bool,),
    "xwayland_nearest": (bool,),
    "xwayland_zero_scaling": (bool,),
    "xwayland_native_res": (bool,),
    "xwayland_xsettings": (bool,),
    "font_family": (str,),
    "disable_hyprland_logo": (bool,),
    "disable_splash_rendering": (bool,),
    "force_default_wallpaper": (int, -1, 2),
    "mouse_move_dpms": (bool,),
    "key_press_dpms": (bool,),
    "layers_hog_kb_focus": (bool,),
    "disable_autoreload": (bool,),
    "enable_swallow": (bool,),
    "swallow_regex": (str,),
    "allow_lock_restore": (bool,),
    "session_lock_xray": (bool,),
    "session_lock_blur": (bool,),
    "close_special_on_empty": (bool,),
    "on_focus_under_fs": (int, 0, 2),
    "exit_win_retains_fs": (int, 0, 3),
    "initial_ws_tracking": (int, 0, 2),
    "middle_click_paste": (bool,),
    "enable_anr_dialog": (bool,),
    "anr_missed_pings": (int, 1, 20),
    "screencopy_force_8b": (bool,),
    "size_limits_tiled": (bool,),
    "disable_scale_notif": (bool,),
    "modal_parent_blocking": (bool,),
    "no_update_news": (bool,),
    "no_donation_nag": (bool,),
    "niri_prefer_no_csd": (bool,),
    "niri_disable_power_key": (bool,),
    "mango_idle_ignore_visible": (bool,),
    "mango_idle_when_fs": (bool,),
    "mango_float_full_to_top": (bool,),
    "debug_overlay": (bool,),
    "debug_damage_blink": (bool,),
    "debug_disable_logs": (bool,),
    "debug_suppress_errors": (bool,),
    "debug_error_limit": (int, 1, 20),
}

HYPR = {
    # Windows & Appearance
    "gaps_in": "general:gaps_in",
    "gaps_out": "general:gaps_out",
    "float_gaps": "general:float_gaps",
    "gaps_workspaces": "general:gaps_workspaces",
    "border": "general:border_size",
    "border_part_of_window": "decoration:border_part_of_window",
    "resize_on_border": "general:resize_on_border",
    "extend_border_grab_area": "general:extend_border_grab_area",
    "hover_icon_on_border": "general:hover_icon_on_border",
    "resize_corner": "general:resize_corner",
    "radius": "decoration:rounding",
    "rounding_power": "decoration:rounding_power",
    "active_opacity": "decoration:active_opacity",
    "inactive_opacity": "decoration:inactive_opacity",
    "fullscreen_opacity": "decoration:fullscreen_opacity",
    "dim_inactive": "decoration:dim_inactive",
    "dim_strength": "decoration:dim_strength",
    "dim_modal": "decoration:dim_modal",
    "dim_special": "decoration:dim_special",
    "dim_around": "decoration:dim_around",
    "snap_enabled": "general:snap:enabled",
    "snap_window_gap": "general:snap:window_gap",
    "snap_monitor_gap": "general:snap:monitor_gap",
    "snap_border_overlap": "general:snap:border_overlap",
    "snap_respect_gaps": "general:snap:respect_gaps",
    "col_active_border": "general:col.active_border",
    "col_inactive_border": "general:col.inactive_border",
    "background_color": "misc:background_color",
    # Layout
    "hypr_layout": "general:layout",
    "single_window_aspect_tolerance": "layout:single_window_aspect_ratio_tolerance",
    "dwindle_force_split": "dwindle:force_split",
    "dwindle_preserve_split": "dwindle:preserve_split",
    "dwindle_smart_split": "dwindle:smart_split",
    "dwindle_smart_resizing": "dwindle:smart_resizing",
    "dwindle_permanent_direction_override": "dwindle:permanent_direction_override",
    "dwindle_special_scale_factor": "dwindle:special_scale_factor",
    "dwindle_split_width_multiplier": "dwindle:split_width_multiplier",
    "dwindle_use_active_for_splits": "dwindle:use_active_for_splits",
    "dwindle_default_split_ratio": "dwindle:default_split_ratio",
    "dwindle_split_bias": "dwindle:split_bias",
    "dwindle_precise_mouse_move": "dwindle:precise_mouse_move",
    "master_mfact": "master:mfact",
    "master_new_status": "master:new_status",
    "master_new_on_top": "master:new_on_top",
    "master_new_on_active": "master:new_on_active",
    "master_orientation": "master:orientation",
    "master_allow_small_split": "master:allow_small_split",
    "master_special_scale_factor": "master:special_scale_factor",
    "master_slave_count_center": "master:slave_count_for_center_master",
    "master_center_fallback": "master:center_master_fallback",
    "master_center_ignores_reserved": "master:center_ignores_reserved",
    "master_smart_resizing": "master:smart_resizing",
    "master_drop_at_cursor": "master:drop_at_cursor",
    "master_always_keep_position": "master:always_keep_position",
    "master_focus_master_on_close": "master:focus_master_on_close",
    "scrolling_column_width": "scrolling:column_width",
    "scrolling_fullscreen_on_one": "scrolling:fullscreen_on_one_column",
    "scrolling_focus_fit_method": "scrolling:focus_fit_method",
    "scrolling_follow_focus": "scrolling:follow_focus",
    "scrolling_follow_min_visible": "scrolling:follow_min_visible",
    "scrolling_explicit_widths": "scrolling:explicit_column_widths",
    "scrolling_direction": "scrolling:direction",
    "scrolling_wrap_focus": "scrolling:wrap_focus",
    "scrolling_wrap_swapcol": "scrolling:wrap_swapcol",
    # Blur
    "blur": "decoration:blur:enabled",
    "blur_size": "decoration:blur:size",
    "blur_passes": "decoration:blur:passes",
    "blur_variant": "decoration:blur:variant",
    "blur_new_optimizations": "decoration:blur:new_optimizations",
    "blur_ignore_opacity": "decoration:blur:ignore_opacity",
    "blur_xray": "decoration:blur:xray",
    "blur_proportional": "decoration:blur:proportional",
    "blur_special": "decoration:blur:special",
    "blur_popups": "decoration:blur:popups",
    "blur_popups_ignorealpha": "decoration:blur:popups_ignorealpha",
    "blur_input_methods": "decoration:blur:input_methods",
    "blur_input_methods_ignorealpha": "decoration:blur:input_methods_ignorealpha",
    "blur_noise": "decoration:blur:noise",
    "blur_contrast": "decoration:blur:contrast",
    "blur_brightness": "decoration:blur:brightness",
    "blur_vibrancy": "decoration:blur:vibrancy",
    "blur_vibrancy_darkness": "decoration:blur:vibrancy_darkness",
    "blur_glass_refraction": "decoration:blur:glass:refraction",
    "blur_glass_size": "decoration:blur:glass:size",
    "blur_glass_roughness": "decoration:blur:glass:roughness",
    "blur_acrylic_refraction": "decoration:blur:acrylic:refraction",
    "blur_acrylic_bulb": "decoration:blur:acrylic:bulb",
    "blur_acrylic_clarity": "decoration:blur:acrylic:clarity",
    "blur_acrylic_aberration": "decoration:blur:acrylic:aberration",
    "blur_acrylic_tint": "decoration:blur:acrylic:tint",
    "blur_aurora_speed": "decoration:blur:aurora:speed",
    "blur_aurora_intensity": "decoration:blur:aurora:intensity",
    "blur_haze_intensity": "decoration:blur:haze:intensity",
    "blur_haze_iridescence": "decoration:blur:haze:iridescence",
    "blur_ripple_strength": "decoration:blur:ripple:strength",
    "blur_ripple_radius": "decoration:blur:ripple:radius",
    "blur_ripple_duration": "decoration:blur:ripple:duration",
    "blur_water_strength": "decoration:blur:water:strength",
    "blur_water_speed": "decoration:blur:water:speed",
    # Effects & Shadows
    "shadows": "decoration:shadow:enabled",
    "shadow_range": "decoration:shadow:range",
    "shadow_render_power": "decoration:shadow:render_power",
    "shadow_sharp": "decoration:shadow:sharp",
    "shadow_scale": "decoration:shadow:scale",
    "shadow_color": "decoration:shadow:color",
    "shadow_color_inactive": "decoration:shadow:color_inactive",
    "glow": "decoration:glow:enabled",
    "glow_range": "decoration:glow:range",
    "glow_render_power": "decoration:glow:render_power",
    "glow_color": "decoration:glow:color",
    "glow_color_inactive": "decoration:glow:color_inactive",
    "motion_blur": "decoration:motion_blur:enabled",
    "motion_blur_samples": "decoration:motion_blur:samples",
    "wobble": "decoration:wobble:enabled",
    "wobble_mesh": "decoration:wobble:mesh",
    "wobble_stiffness": "decoration:wobble:stiffness",
    "wobble_damping": "decoration:wobble:damping",
    "wobble_mass": "decoration:wobble:mass",
    "wobble_intensity": "decoration:wobble:intensity",
    "screen_shader": "decoration:screen_shader",
    # Animations
    "animations": "animations:enabled",
    "workspace_wraparound": "animations:workspace_wraparound",
    "animate_manual_resizes": "misc:animate_manual_resizes",
    "animate_mouse_windowdragging": "misc:animate_mouse_windowdragging",
    # Groups
    "group_auto_group": "group:auto_group",
    "group_insert_after_current": "group:insert_after_current",
    "group_focus_removed_window": "group:focus_removed_window",
    "group_merge_on_drag": "group:merge_groups_on_drag",
    "group_merge_on_groupbar": "group:merge_groups_on_groupbar",
    "group_drag_into_group": "group:drag_into_group",
    "group_on_movetoworkspace": "group:group_on_movetoworkspace",
    "groupbar_enabled": "group:groupbar:enabled",
    "groupbar_disable_when_only": "group:groupbar:disable_when_only",
    "groupbar_height": "group:groupbar:height",
    "groupbar_font_size": "group:groupbar:font_size",
    "groupbar_font_family": "group:groupbar:font_family",
    "groupbar_gradients": "group:groupbar:gradients",
    "groupbar_stacked": "group:groupbar:stacked",
    "groupbar_render_titles": "group:groupbar:render_titles",
    "groupbar_scrolling": "group:groupbar:scrolling",
    "groupbar_middle_click_close": "group:groupbar:middle_click_close",
    "groupbar_rounding": "group:groupbar:rounding",
    "groupbar_indicator_height": "group:groupbar:indicator_height",
    "groupbar_indicator_gap": "group:groupbar:indicator_gap",
    "groupbar_gaps_in": "group:groupbar:gaps_in",
    "groupbar_gaps_out": "group:groupbar:gaps_out",
    "groupbar_keep_upper_gap": "group:groupbar:keep_upper_gap",
    "groupbar_blur": "group:groupbar:blur",
    "groupbar_col_active": "group:groupbar:col.active",
    "groupbar_col_inactive": "group:groupbar:col.inactive",
    # Overview / Binds / Workspaces
    "workspace_back_and_forth": "binds:workspace_back_and_forth",
    "hide_special_on_ws_change": "binds:hide_special_on_workspace_change",
    "allow_workspace_cycles": "binds:allow_workspace_cycles",
    "workspace_center_on": "binds:workspace_center_on",
    "focus_preferred_method": "binds:focus_preferred_method",
    "movefocus_cycles_fullscreen": "binds:movefocus_cycles_fullscreen",
    "movefocus_cycles_groupfirst": "binds:movefocus_cycles_groupfirst",
    "window_dir_monitor_fallback": "binds:window_direction_monitor_fallback",
    "allow_pin_fullscreen": "binds:allow_pin_fullscreen",
    "drag_threshold": "binds:drag_threshold",
    "drag_center_window": "binds:drag_center_window",
    "pass_mouse_when_bound": "binds:pass_mouse_when_bound",
    "scroll_event_delay": "binds:scroll_event_delay",
    "disable_keybind_grabbing": "binds:disable_keybind_grabbing",
    # Keyboard
    "kb_layout": "input:kb_layout",
    "kb_variant": "input:kb_variant",
    "kb_model": "input:kb_model",
    "kb_options": "input:kb_options",
    "kb_rules": "input:kb_rules",
    "repeat_rate": "input:repeat_rate",
    "repeat_delay": "input:repeat_delay",
    "numlock_by_default": "input:numlock_by_default",
    "resolve_binds_by_sym": "input:resolve_binds_by_sym",
    # Mouse & Focus
    "mouse_speed": "input:sensitivity",
    "mouse_flat": "input:accel_profile",
    "force_no_accel": "input:force_no_accel",
    "mouse_natural": "input:natural_scroll",
    "mouse_left_handed": "input:left_handed",
    "scroll_factor": "input:scroll_factor",
    "scroll_method": "input:scroll_method",
    "scroll_button": "input:scroll_button",
    "scroll_button_lock": "input:scroll_button_lock",
    "input_rotation": "input:rotation",
    "emulate_discrete_scroll": "input:emulate_discrete_scroll",
    "off_window_axis_events": "input:off_window_axis_events",
    "follow_mouse": "input:follow_mouse",
    "follow_mouse_threshold": "input:follow_mouse_threshold",
    "follow_mouse_shrink": "input:follow_mouse_shrink",
    "mouse_refocus": "input:mouse_refocus",
    "focus_on_close": "input:focus_on_close",
    "float_switch_override_focus": "input:float_switch_override_focus",
    "swallow_focus_click": "input:swallow_focus_click",
    "no_focus_fallback": "general:no_focus_fallback",
    "special_fallthrough": "input:special_fallthrough",
    "focus_on_activate": "misc:focus_on_activate",
    "mouse_move_focuses_monitor": "misc:mouse_move_focuses_monitor",
    "always_follow_on_dnd": "misc:always_follow_on_dnd",
    # Touchpad & Gestures
    "tp_tap": "input:touchpad:tap-to-click",
    "tp_tap_and_drag": "input:touchpad:tap-and-drag",
    "tp_drag_lock": "input:touchpad:drag_lock",
    "tp_natural": "input:touchpad:natural_scroll",
    "tp_dwt": "input:touchpad:disable_while_typing",
    "tp_scroll_factor": "input:touchpad:scroll_factor",
    "tp_clickfinger": "input:touchpad:clickfinger_behavior",
    "tp_middle_emulation": "input:touchpad:middle_button_emulation",
    "tp_tap_button_map": "input:touchpad:tap_button_map",
    "tp_flip_x": "input:touchpad:flip_x",
    "tp_flip_y": "input:touchpad:flip_y",
    "tp_drag_3fg": "input:touchpad:drag_3fg",
    "gesture_swipe_distance": "gestures:workspace_swipe_distance",
    "gesture_swipe_invert": "gestures:workspace_swipe_invert",
    "gesture_swipe_touch": "gestures:workspace_swipe_touch",
    "gesture_swipe_touch_invert": "gestures:workspace_swipe_touch_invert",
    "gesture_swipe_min_speed": "gestures:workspace_swipe_min_speed_to_force",
    "gesture_swipe_cancel_ratio": "gestures:workspace_swipe_cancel_ratio",
    "gesture_swipe_create_new": "gestures:workspace_swipe_create_new",
    "gesture_swipe_dir_lock": "gestures:workspace_swipe_direction_lock",
    "gesture_swipe_dir_lock_thresh": "gestures:workspace_swipe_direction_lock_threshold",
    "gesture_swipe_forever": "gestures:workspace_swipe_forever",
    "gesture_swipe_use_r": "gestures:workspace_swipe_use_r",
    "gesture_close_timeout": "gestures:close_max_timeout",
    "gesture_scroll_snap_grid": "gestures:scrolling:move_snap_to_grid",
    "gesture_scroll_snap_cursor": "gestures:scrolling:move_snap_cursor",
    # Cursor
    "cursor_invisible": "cursor:invisible",
    "cursor_inactive_timeout": "cursor:inactive_timeout",
    "cursor_hide_on_key_press": "cursor:hide_on_key_press",
    "cursor_hide_on_touch": "cursor:hide_on_touch",
    "cursor_hide_on_tablet": "cursor:hide_on_tablet",
    "cursor_no_warps": "cursor:no_warps",
    "cursor_persistent_warps": "cursor:persistent_warps",
    "cursor_warp_on_ws": "cursor:warp_on_change_workspace",
    "cursor_warp_on_mon": "cursor:warp_on_monitor_change",
    "cursor_warp_on_special": "cursor:warp_on_toggle_special",
    "cursor_no_hw": "cursor:no_hardware_cursors",
    "cursor_no_break_fs_vrr": "cursor:no_break_fs_vrr",
    "cursor_min_refresh_rate": "cursor:min_refresh_rate",
    "cursor_hotspot_padding": "cursor:hotspot_padding",
    "cursor_zoom_factor": "cursor:zoom_factor",
    "cursor_zoom_rigid": "cursor:zoom_rigid",
    "cursor_zoom_disable_aa": "cursor:zoom_disable_aa",
    "cursor_zoom_detached": "cursor:zoom_detached_camera",
    "cursor_enable_hyprcursor": "cursor:enable_hyprcursor",
    "cursor_sync_gsettings": "cursor:sync_gsettings_theme",
    "cursor_default_monitor": "cursor:default_monitor",
    # Render, XWayland & System
    "vrr": "misc:vrr",
    "allow_tearing": "general:allow_tearing",
    "direct_scanout": "render:direct_scanout",
    "cm_enabled": "render:cm_enabled",
    "cm_auto_hdr": "render:cm_auto_hdr",
    "cm_sdr_eotf": "render:cm_sdr_eotf",
    "send_content_type": "render:send_content_type",
    "new_render_scheduling": "render:new_render_scheduling",
    "async_commit": "render:async_commit",
    "non_shader_cm": "render:non_shader_cm",
    "use_fp16": "render:use_fp16",
    "expand_undersized": "render:expand_undersized_textures",
    "xp_mode": "render:xp_mode",
    "ctm_animation": "render:ctm_animation",
    "nvidia_anti_flicker": "opengl:nvidia_anti_flicker",
    "vfr": "debug:vfr",
    "damage_tracking": "debug:damage_tracking",
    "render_unfocused_fps": "misc:render_unfocused_fps",
    "prefer_hdr": "quirks:prefer_hdr",
    "xwayland_enabled": "xwayland:enabled",
    "xwayland_nearest": "xwayland:use_nearest_neighbor",
    "xwayland_zero_scaling": "xwayland:force_zero_scaling",
    "font_family": "misc:font_family",
    "disable_hyprland_logo": "misc:disable_hyprland_logo",
    "disable_splash_rendering": "misc:disable_splash_rendering",
    "force_default_wallpaper": "misc:force_default_wallpaper",
    "mouse_move_dpms": "misc:mouse_move_enables_dpms",
    "key_press_dpms": "misc:key_press_enables_dpms",
    "layers_hog_kb_focus": "misc:layers_hog_keyboard_focus",
    "disable_autoreload": "misc:disable_autoreload",
    "enable_swallow": "misc:enable_swallow",
    "swallow_regex": "misc:swallow_regex",
    "allow_lock_restore": "misc:allow_session_lock_restore",
    "session_lock_xray": "misc:session_lock_xray",
    "session_lock_blur": "misc:session_lock_blur",
    "close_special_on_empty": "misc:close_special_on_empty",
    "on_focus_under_fs": "misc:on_focus_under_fullscreen",
    "exit_win_retains_fs": "misc:exit_window_retains_fullscreen",
    "initial_ws_tracking": "misc:initial_workspace_tracking",
    "middle_click_paste": "misc:middle_click_paste",
    "enable_anr_dialog": "misc:enable_anr_dialog",
    "anr_missed_pings": "misc:anr_missed_pings",
    "screencopy_force_8b": "misc:screencopy_force_8b",
    "size_limits_tiled": "misc:size_limits_tiled",
    "disable_scale_notif": "misc:disable_scale_notification",
    "modal_parent_blocking": "general:modal_parent_blocking",
    "no_update_news": "ecosystem:no_update_news",
    "no_donation_nag": "ecosystem:no_donation_nag",
    "debug_overlay": "debug:overlay",
    "debug_damage_blink": "debug:damage_blink",
    "debug_disable_logs": "debug:disable_logs",
    "debug_suppress_errors": "debug:suppress_errors",
    "debug_error_limit": "debug:error_limit",
}

MANGO = {
    # Windows & Appearance
    "gaps_in": ["gap_inner_horizontal", "gap_inner_vertical"],
    "gaps_out": ["gap_outer_horizontal", "gap_outer_vertical"],
    "smart_gaps": ["smart_gaps"],
    "border": ["border_px"],
    "no_border_when_single": ["no_border_when_single"],
    "radius": ["border_radius"],
    "no_radius_when_single": ["no_radius_when_single"],
    "active_opacity": ["focused_opacity"],
    "inactive_opacity": ["unfocused_opacity"],
    "dim_inactive": ["dim_enable"],
    "snap_enabled": ["enable_floating_snap"],
    "snap_window_gap": ["snap_distance"],
    "col_active_border": ["focus_color"],
    "col_inactive_border": ["border_color"],
    "col_urgent_border": ["urgent_color"],
    "background_color": ["root_color"],
    # Layout
    "dwindle_preserve_split": ["dwindle_preserve_split"],
    "dwindle_smart_split": ["dwindle_smart_split"],
    "mango_dwindle_drop_simple_split": ["dwindle_drop_simple_split"],
    "mango_dwindle_manual_split": ["dwindle_manual_split"],
    "master_mfact": ["default_master_factor"],
    "master_new_on_top": ["new_is_master"],
    "mango_default_master_count": ["default_master_count"],
    "mango_tag_num": ["tag_num"],
    "scrolling_column_width": ["scroller_default_proportion"],
    "scrolling_explicit_widths": ["scroller_proportion_preset"],
    "mango_scroller_structs": ["scroller_structs"],
    "mango_scroller_focus_center": ["scroller_focus_center"],
    "mango_scroller_prefer_center": ["scroller_prefer_center"],
    "mango_edge_scroller_pointer_focus": ["edge_scroller_pointer_focus"],
    "mango_scroller_single_prop": ["scroller_default_proportion_single"],
    "mango_monocle_tab_mode": ["monocle_tab_mode"],
    "mango_monocle_no_border": ["monocle_no_border"],
    "mango_monocle_no_gap": ["monocle_no_gap"],
    "mango_monocle_no_radius": ["monocle_no_radius"],
    "mango_deck_tab_mode": ["deck_tab_mode"],
    "mango_scratchpad_width": ["scratchpad_width_ratio"],
    "mango_scratchpad_height": ["scratchpad_height_ratio"],
    # Blur
    "blur": ["blur"],
    "blur_size": ["blur_params_radius"],
    "blur_passes": ["blur_params_num_passes"],
    "blur_new_optimizations": ["blur_optimized"],
    "blur_layer": ["blur_layer"],
    "blur_noise": ["blur_params_noise"],
    "blur_contrast": ["blur_params_contrast"],
    "blur_brightness": ["blur_params_brightness"],
    "blur_saturation": ["blur_params_saturation"],
    # Shadows
    "shadows": ["shadows"],
    "shadow_range": ["shadows_blur"],
    "shadow_spread": ["shadows_size"],
    "shadow_offset_x": ["shadows_position_x"],
    "shadow_offset_y": ["shadows_position_y"],
    "shadow_color": ["shadows_color"],
    "shadow_only_floating": ["shadow_only_floating"],
    "layer_shadows": ["layer_shadows"],
    # Animations
    "animations": ["animations"],
    "mango_layer_animations": ["layer_animations"],
    "mango_anim_type_open": ["animation_type_open"],
    "mango_anim_type_close": ["animation_type_close"],
    "mango_anim_fade_in": ["animation_fade_in"],
    "mango_anim_fade_out": ["animation_fade_out"],
    "mango_tag_anim_dir": ["tag_animation_direction"],
    "mango_zoom_initial_ratio": ["zoom_initial_ratio"],
    "mango_zoom_end_ratio": ["zoom_end_ratio"],
    "mango_anim_dur_open": ["animation_duration_open"],
    "mango_anim_dur_close": ["animation_duration_close"],
    "mango_anim_dur_move": ["animation_duration_move"],
    "mango_anim_dur_tag": ["animation_duration_tag"],
    "mango_anim_dur_focus": ["animation_duration_focus"],
    # Overview
    "mango_enable_hotarea": ["enable_hotarea"],
    "mango_hotarea_size": ["hotarea_size"],
    "mango_hotarea_disable_fs": ["hotarea_disable_on_fullscreen"],
    "mango_overview_gap_inner": ["overview_gap_inner"],
    "mango_overview_gap_outer": ["overview_gap_outer"],
    "mango_ws_overview_border": ["workspace_overview_border_width"],
    "mango_ws_overview_gap": ["workspace_overview_gap"],
    "mango_ws_overview_scroll_dir": ["workspace_overview_scroll_direction"],
    "mango_ws_overview_unfocused_dim": ["workspace_overview_unfocused_dim_opacity"],
    # Keyboard
    "kb_layout": ["xkb_rules_layout"],
    "kb_variant": ["xkb_rules_variant"],
    "kb_model": ["xkb_rules_model"],
    "kb_options": ["xkb_rules_options"],
    "kb_rules": ["xkb_rules_rules"],
    "repeat_rate": ["repeat_rate"],
    "repeat_delay": ["repeat_delay"],
    "numlock_by_default": ["numlock_on"],
    # Mouse & Focus
    "mouse_speed": ["mouse_accel_speed"],
    "mouse_flat": ["mouse_accel_profile"],
    "mouse_natural": ["mouse_natural_scrolling"],
    "mouse_left_handed": ["mouse_left_handed"],
    "mouse_middle_emulation": ["mouse_middle_button_emulation"],
    "scroll_factor": ["axis_scroll_factor"],
    "follow_mouse": ["sloppy_focus"],
    "focus_on_activate": ["focus_on_activate"],
    "mango_focus_cross_monitor": ["focus_cross_monitor"],
    "mango_focus_cross_tag": ["focus_cross_tag"],
    "mango_drag_tile_to_tile": ["drag_tile_to_tile"],
    # Touchpad & Gestures
    "tp_disable": ["disable_trackpad"],
    "tp_tap": ["tap_to_click"],
    "tp_tap_and_drag": ["tap_and_drag"],
    "tp_drag_lock": ["drag_lock"],
    "tp_natural": ["trackpad_natural_scrolling"],
    "tp_dwt": ["trackpad_disable_while_typing"],
    "tp_left_handed": ["trackpad_left_handed"],
    "tp_middle_emulation": ["trackpad_middle_button_emulation"],
    "mango_swipe_min_threshold": ["swipe_min_threshold"],
    # Cursor
    "cursor_size": ["cursor_size"],
    "warp_mouse_to_focus": ["warp_cursor"],
    # System
    "mango_idle_ignore_visible": ["idle_inhibit_ignore_visible"],
    "mango_idle_when_fs": ["idle_inhibit_when_fullscreen"],
    "mango_float_full_to_top": ["float_full_to_top"],
}

SWAY = {
    # Windows & Appearance
    "gaps_in": "gaps inner {}",
    "gaps_out": "gaps outer {}",
    "sway_smart_gaps": "smart_gaps {}",
    "border": "default_border pixel {}",
    "sway_smart_borders": "smart_borders {}",
    "sway_hide_edge_borders": "hide_edge_borders {}",
    "title_align": "title_align {}",
    "sway_titlebar_border": "titlebar_border_thickness {}",
    # Layout
    "sway_default_orientation": "default_orientation {}",
    "sway_workspace_layout": "workspace_layout {}",
    "sway_tiling_drag": "tiling_drag {}",
    # Overview / Workspaces
    "sway_ws_back_and_forth": "workspace_auto_back_and_forth {}",
    "sway_focus_wrapping": "focus_wrapping {}",
    "sway_focus_on_activation": "focus_on_window_activation {}",
    "sway_popup_during_fs": "popup_during_fullscreen {}",
    "sway_show_marks": "show_marks {}",
    # Keyboard
    "kb_layout": 'input type:keyboard xkb_layout "{}"',
    "kb_variant": 'input type:keyboard xkb_variant "{}"',
    "kb_model": 'input type:keyboard xkb_model "{}"',
    "kb_options": 'input type:keyboard xkb_options "{}"',
    "kb_rules": 'input type:keyboard xkb_rules "{}"',
    "repeat_rate": "input type:keyboard repeat_rate {}",
    "repeat_delay": "input type:keyboard repeat_delay {}",
    "numlock_by_default": "input type:keyboard xkb_numlock {}",
    "sway_capslock": "input type:keyboard xkb_capslock {}",
    # Mouse & Focus
    "mouse_speed": "input type:pointer pointer_accel {}",
    "mouse_flat": "input type:pointer accel_profile {}",
    "mouse_natural": "input type:pointer natural_scroll {}",
    "mouse_left_handed": "input type:pointer left_handed {}",
    "mouse_middle_emulation": "input type:pointer middle_emulation {}",
    "scroll_factor": "input type:pointer scroll_factor {}",
    "scroll_button": "input type:pointer scroll_button {}",
    "scroll_button_lock": "input type:pointer scroll_button_lock {}",
    "follow_mouse": "focus_follows_mouse {}",
    # Touchpad
    "tp_tap": "input type:touchpad tap {}",
    "tp_tap_and_drag": "input type:touchpad drag {}",
    "tp_drag_lock": "input type:touchpad drag_lock {}",
    "tp_natural": "input type:touchpad natural_scroll {}",
    "tp_dwt": "input type:touchpad dwt {}",
    "tp_dwtp": "input type:touchpad dwtp {}",
    "tp_scroll_factor": "input type:touchpad scroll_factor {}",
    "tp_clickfinger": "input type:touchpad click_method {}",
    "tp_middle_emulation": "input type:touchpad middle_emulation {}",
    "tp_tap_button_map": "input type:touchpad tap_button_map {}",
    "tp_left_handed": "input type:touchpad left_handed {}",
    "tp_accel_speed": "input type:touchpad pointer_accel {}",
    "tp_flat": "input type:touchpad accel_profile {}",
    # Cursor
    "cursor_inactive_timeout": "seat * hide_cursor {}",
    "cursor_hide_on_key_press": "seat * hide_cursor when-typing {}",
    "sway_mouse_warping": "mouse_warping {}",
    # System
    "xwayland_enabled": "xwayland {}",
}

UMBRIEL = {
    # Windows & Appearance
    "gaps_in": "layout.gap",
    "border": "appearance.border_width",
    "resize_on_border": "input.tiled_edge_resize",
    "radius": "appearance.corner_radius",
    "background_color": "colors.backdrop",
    "title_bar_mode": "appearance.title_bar.mode",
    "title_bar_height": "appearance.title_bar.height",
    "title_align": "appearance.title_bar.title_align",
    "title_bar_button_position": "appearance.title_bar.button_position",
    "title_bar_button_glyph": "appearance.title_bar.button_glyph",
    "title_bar_button_background": "appearance.title_bar.button_background",
    # Layout
    "umbriel_layout": "layout.mode",
    "umbriel_client_maximize": "layout.client_maximize",
    "umbriel_stacking_drop_zones": "layout.stacking.drop_zones",
    # Blur
    "blur": "appearance.blur.enabled",
    "blur_size": "appearance.blur.radius",
    "blur_passes": "appearance.blur.passes",
    "blur_client_requests": "appearance.blur.client_requests",
    # Shadows
    "shadows": "appearance.shadow.enabled",
    "shadow_range": "appearance.shadow.softness",
    "shadow_offset_x": "appearance.shadow.offset_x",
    "shadow_offset_y": "appearance.shadow.offset_y",
    # Animations
    "animations": "animation.enabled",
    "umbriel_anim_duration": "animation.duration_ms",
    "umbriel_anim_curve": "animation.curve",
    "umbriel_anim_win_in_scale": "animation.windows_in.scale",
    "umbriel_anim_win_out_scale": "animation.windows_out.scale",
    # Keyboard
    "kb_layout": "input.keyboard.layout",
    "kb_variant": "input.keyboard.variant",
    "kb_model": "input.keyboard.model",
    "kb_options": "input.keyboard.options",
    "repeat_rate": "input.keyboard.repeat_rate",
    "repeat_delay": "input.keyboard.repeat_delay",
    "numlock_by_default": "input.keyboard.numlock_toggle",
    # Mouse & Focus
    "mouse_speed": "input.mouse.sensitivity",
    "mouse_flat": "input.mouse.accel_profile",
    "mouse_natural": "input.mouse.natural_scroll",
    "mouse_left_handed": "input.mouse.left_handed",
    "follow_mouse": "input.focus.follows_mouse",
    "focus_on_activate": "general.focus_on_activate",
    "umbriel_hover_raises": "input.focus.hover_raises",
    "umbriel_hover_raise_delay": "input.focus.hover_raise_delay_ms",
    "umbriel_refocus_raises": "input.focus.refocus_raises",
    # Touchpad
    "tp_tap": "input.touchpad.tap",
    "tp_natural": "input.touchpad.natural_scroll",
    "tp_dwt": "input.touchpad.disable_while_typing",
    # Cursor
    "cursor_theme": "input.cursor.theme",
    "cursor_size": "input.cursor.size",
    "cursor_inactive_timeout": "input.cursor.hide_timeout_ms",
    "cursor_hide_on_key_press": "input.cursor.hide_when_typing",
    # System
    "xwayland_enabled": "general.xwayland",
    "xwayland_native_res": "general.xwayland_native_resolution",
    "xwayland_xsettings": "general.xwayland_xsettings",
    "nvidia_anti_flicker": "general.nvidia_sync_workaround",
    "modal_parent_blocking": "general.attach_modal_dialogs",
}

NIRI = [
    # Windows & Appearance
    "gaps_in", "border", "radius", "active_opacity", "inactive_opacity",
    "focus_ring", "focus_ring_width", "focus_ring_active_color", "focus_ring_inactive_color",
    "col_active_border", "col_inactive_border", "col_urgent_border",
    # Layout
    "scrolling_column_width", "niri_center_focused_column", "niri_always_center_single",
    "niri_empty_ws_above_first", "niri_default_column_display",
    "niri_strut_top", "niri_strut_bottom", "niri_strut_left", "niri_strut_right",
    # Shadows
    "shadows", "shadow_range", "shadow_spread", "shadow_offset_x", "shadow_offset_y",
    "shadow_color", "shadow_draw_behind",
    # Animations
    "animations", "niri_anim_slowdown",
    # Tabs
    "niri_tab_indicator", "niri_tab_hide_single", "niri_tab_place_within",
    "niri_tab_position", "niri_tab_width", "niri_tab_gap", "niri_tab_gaps_between",
    "niri_tab_corner_radius",
    # Overview
    "niri_overview_zoom", "niri_overview_backdrop", "niri_hotkey_overlay_skip",
    # Keyboard
    "kb_layout", "kb_variant", "kb_model", "kb_options", "kb_rules",
    "repeat_rate", "repeat_delay", "numlock_by_default", "niri_track_layout",
    # Mouse & Focus
    "mouse_speed", "mouse_flat", "mouse_natural", "mouse_left_handed", "mouse_middle_emulation",
    "scroll_factor", "scroll_button", "scroll_button_lock", "follow_mouse",
    # Touchpad
    "tp_disable", "tp_tap", "tp_tap_and_drag", "tp_drag_lock", "tp_natural",
    "tp_dwt", "tp_dwtp", "tp_scroll_factor", "tp_clickfinger", "tp_middle_emulation",
    "tp_tap_button_map", "tp_left_handed", "tp_disabled_on_ext_mouse",
    "tp_accel_speed", "tp_flat",
    # Cursor
    "cursor_theme", "cursor_size", "cursor_inactive_timeout",
    "cursor_hide_on_key_press", "warp_mouse_to_focus",
    # System
    "niri_prefer_no_csd", "niri_disable_power_key",
]

SUPPORTED = {
    "hyprland": list(HYPR),
    "mango": list(MANGO),
    "sway": list(SWAY),
    "umbriel": list(UMBRIEL),
    "niri": list(NIRI),
}

BIND_MODS = ("SUPER", "CTRL", "ALT", "SHIFT")

_BASE_BIND_ACTIONS = [
    "exec", "close", "fullscreen", "float",
    "focus_left", "focus_right", "focus_up", "focus_down",
    "move_left", "move_right", "move_up", "move_down",
    "ws_switch", "ws_move",
]

BIND_ACTIONS = {
    "hyprland": _BASE_BIND_ACTIONS + [
        "maximize", "resize_left", "resize_right", "resize_up", "resize_down",
        "ws_next", "ws_prev", "special_ws", "pin",
        "mouse_drag", "mouse_resize", "reload", "exit",
    ],
    "niri": _BASE_BIND_ACTIONS + ["overview", "exit"],
    "sway": _BASE_BIND_ACTIONS + [
        "resize_left", "resize_right", "resize_up", "resize_down",
        "ws_next", "ws_prev", "reload", "exit",
    ],
    "mango": _BASE_BIND_ACTIONS + ["overview", "reload", "exit"],
    "umbriel": _BASE_BIND_ACTIONS + ["pin", "overview", "exit"],
}


def clean_binds(comp, raw):
    if raw is None:
        return []
    if not isinstance(raw, list):
        raise ValueError("binds must be a list")
    allowed = set(BIND_ACTIONS[comp])
    cleaned = []
    for item in raw:
        if not isinstance(item, dict):
            raise ValueError("invalid bind entry")
        mods_in = item.get("mods") or []
        if not isinstance(mods_in, list):
            raise ValueError("invalid bind mods")
        mods = [m for m in BIND_MODS if m in mods_in]
        key = str(item.get("key") or "").strip()
        if not re.fullmatch(r"[A-Za-z0-9_:\-]{1,40}", key):
            raise ValueError("invalid bind key: " + key)
        action = str(item.get("action") or "").strip()
        if action not in allowed:
            raise ValueError("unsupported bind action: " + action)
        arg = str(item.get("arg") or "").strip()
        if action == "exec":
            if not arg or len(arg) > 240 or any(ord(c) < 32 for c in arg):
                raise ValueError("invalid command for exec bind")
            if comp == "mango" and "," in arg:
                raise ValueError("mango spawn command cannot contain commas")
        elif action in ("ws_switch", "ws_move"):
            if not re.fullmatch(r"\d{1,2}", arg) or not (1 <= int(arg) <= 20):
                raise ValueError("workspace must be 1..20")
            arg = str(int(arg))
        else:
            arg = ""
        entry = {
            "mods": mods,
            "key": key,
            "action": action,
            "arg": arg,
            "repeat": bool(item.get("repeat", False)),
            "locked": bool(item.get("locked", False)),
        }
        rep = item.get("replaces")
        if isinstance(rep, dict):
            r_mods_in = rep.get("mods") or []
            r_key = str(rep.get("key") or "").strip()
            if isinstance(r_mods_in, list) and re.fullmatch(r"[A-Za-z0-9_:\-]{1,40}", r_key):
                r_mods = [m for m in BIND_MODS if m in r_mods_in]
                same_combo = (r_mods == mods and r_key.lower() == key.lower())
                if not same_combo:
                    if comp not in ("hyprland", "sway"):
                        raise ValueError("%s cannot unbind the old shortcut automatically; remove it from your config first" % comp)
                    entry["replaces"] = {"mods": r_mods, "key": r_key, "locked": bool(rep.get("locked", False))}
                elif comp == "sway":
                    entry["replaces"] = {"mods": r_mods, "key": r_key, "locked": bool(rep.get("locked", False))}
        cleaned.append(entry)
    return cleaned


def _norm_bind_combo(combo):
    parts = [p.strip() for p in re.split(r"\s*\+\s*", str(combo or "")) if p.strip()]
    if not parts:
        return ""
    mod_aliases = {
        "super": "SUPER", "mod4": "SUPER", "meta": "SUPER", "logo": "SUPER", "win": "SUPER",
        "ctrl": "CTRL", "control": "CTRL",
        "alt": "ALT", "mod1": "ALT",
        "shift": "SHIFT",
    }
    mod_order = ["SUPER", "CTRL", "ALT", "SHIFT"]
    mods, keys = set(), []
    for p in parts:
        low = p.lower()
        if low in mod_aliases:
            mods.add(mod_aliases[low])
        else:
            keys.append(low)
    ordered = [m for m in mod_order if m in mods] + keys
    return " + ".join(ordered)


def _eval_lua_expr(expr, env):
    """Evaluate simple Lua string/arithmetic expressions (literals, vars, .., tostring, %)."""
    expr = expr.strip()
    if not expr:
        return ""
    # Split top-level `..` concatenations
    parts, cur, quote, depth = [], [], None, 0
    i = 0
    while i < len(expr):
        ch = expr[i]
        if quote:
            cur.append(ch)
            if ch == "\\" and i + 1 < len(expr):
                cur.append(expr[i + 1])
                i += 2
                continue
            if ch == quote:
                quote = None
            i += 1
            continue
        if ch in ('"', "'"):
            quote = ch
            cur.append(ch)
            i += 1
            continue
        if ch in "({[":
            depth += 1
            cur.append(ch)
            i += 1
            continue
        if ch in ")}]":
            depth = max(0, depth - 1)
            cur.append(ch)
            i += 1
            continue
        if depth == 0 and expr[i:i + 2] == "..":
            parts.append("".join(cur).strip())
            cur = []
            i += 2
            continue
        cur.append(ch)
        i += 1
    parts.append("".join(cur).strip())

    out = []
    for p in parts:
        if not p:
            continue
        if len(p) >= 2 and p[0] == p[-1] and p[0] in ('"', "'"):
            out.append(p[1:-1].replace('\\"', '"').replace("\\'", "'").replace("\\\\", "\\"))
            continue
        m = re.fullmatch(r"tostring\s*\((.+)\)", p)
        if m:
            inner = m.group(1).strip()
            if inner in env:
                out.append(str(env[inner]))
                continue
            m_mod = re.fullmatch(r"([A-Za-z_]\w*)\s*%\s*(\d+)", inner)
            if m_mod and m_mod.group(1) in env:
                try:
                    out.append(str(int(env[m_mod.group(1)]) % int(m_mod.group(2))))
                    continue
                except Exception:
                    pass
            m_arith = re.fullmatch(r"([A-Za-z_]\w*)\s*([+-])\s*(\d+)", inner)
            if m_arith and m_arith.group(1) in env:
                try:
                    v = int(env[m_arith.group(1)])
                    d = int(m_arith.group(3))
                    out.append(str(v + d if m_arith.group(2) == "+" else v - d))
                    continue
                except Exception:
                    pass
            out.append(_eval_lua_expr(inner, env))
            continue
        if p in env:
            out.append(str(env[p]))
            continue
        out.append(p)
    return "".join(out)


def _split_lua_args(arg_str):
    args, cur, quote, depth = [], [], None, 0
    i = 0
    while i < len(arg_str):
        ch = arg_str[i]
        if quote:
            cur.append(ch)
            if ch == "\\" and i + 1 < len(arg_str):
                cur.append(arg_str[i + 1])
                i += 2
                continue
            if ch == quote:
                quote = None
            i += 1
            continue
        if ch in ('"', "'"):
            quote = ch
            cur.append(ch)
            i += 1
            continue
        if ch in "({[":
            depth += 1
            cur.append(ch)
            i += 1
            continue
        if ch in ")}]":
            depth = max(0, depth - 1)
            cur.append(ch)
            i += 1
            continue
        if depth == 0 and ch == ",":
            args.append("".join(cur).strip())
            cur = []
            i += 1
            continue
        cur.append(ch)
        i += 1
    if cur or args:
        args.append("".join(cur).strip())
    return args


def _parse_lua_dsp_detail(act_expr, env):
    act_expr = act_expr.strip()
    m_exec = re.match(r"hl\.dsp\.exec_cmd\s*\((.+)\)\s*$", act_expr)
    if m_exec:
        return _eval_lua_expr(m_exec.group(1), env)
    m_tbl = re.search(r"hl\.dsp\.[A-Za-z0-9_.]+\s*\(\s*\{(.*)\}\s*\)\s*$", act_expr)
    if m_tbl:
        body = m_tbl.group(1)
        pairs = []
        for raw in _split_lua_args(body):
            kv = re.match(r"([A-Za-z_]\w*)\s*=\s*(.+)$", raw)
            if not kv:
                continue
            k, v = kv.group(1), _eval_lua_expr(kv.group(2), env)
            if k == "relative":
                continue
            if k in ("direction", "mode", "name"):
                dir_map = {"l": "left", "r": "right", "u": "up", "d": "down"}
                pairs.append(dir_map.get(v, v))
            elif k == "workspace":
                pairs.append("workspace " + v)
            elif k in ("x", "y"):
                pairs.append("%s=%s" % (k, v))
            else:
                pairs.append(v)
        return ", ".join(p for p in pairs if p)
    return ""


def _strip_lua_comment(line):
    quote = None
    i = 0
    while i < len(line):
        ch = line[i]
        if quote:
            if ch == "\\" and i + 1 < len(line):
                i += 2
                continue
            if ch == quote:
                quote = None
            i += 1
            continue
        if ch in ('"', "'"):
            quote = ch
            i += 1
            continue
        if line[i:i + 2] == "--":
            return line[:i]
        i += 1
    return line


def hypr_lua_bind_details(main):
    """Map normalized combo -> human-readable detail extracted from Hyprland Lua config."""
    if main.suffix != ".lua":
        return {}
    text = _gather_hypr_lua(main, Path("/__never_skip__"))
    env = {}
    details = {}

    def process_lines(lines, local_env):
        i = 0
        while i < len(lines):
            raw = _strip_lua_comment(lines[i]).strip()
            if not raw:
                i += 1
                continue
            # Simple numeric for loop: for v = a, b do ... end
            mf = re.match(r"^for\s+([A-Za-z_]\w*)\s*=\s*(-?\d+)\s*,\s*(-?\d+)\s+do\b", raw)
            if mf:
                var, start, end = mf.group(1), int(mf.group(2)), int(mf.group(3))
                body = []
                depth = 1
                i += 1
                while i < len(lines) and depth > 0:
                    ln = _strip_lua_comment(lines[i]).strip()
                    if re.match(r"^(?:for|if|while|function)\b", ln) and not re.search(r"\bend\b", ln):
                        depth += 1
                    elif re.match(r"^end\b", ln):
                        depth -= 1
                        if depth == 0:
                            i += 1
                            break
                    body.append(lines[i])
                    i += 1
                if abs(end - start) <= 40:
                    step = 1 if end >= start else -1
                    for val in range(start, end + step, step):
                        sub_env = dict(local_env)
                        sub_env[var] = val
                        process_lines(body, sub_env)
                continue

            # Variable assignment: local foo = _G.foo or "bar"  /  foo = "bar"
            mv = re.match(r"^(?:local\s+)?([A-Za-z_]\w*)\s*=\s*(.+)$", raw)
            if mv and not raw.startswith("hl."):
                vname, rhs = mv.group(1), mv.group(2).strip()
                m_or = re.match(r"_G\.([A-Za-z_]\w*)\s+or\s+(.+)$", rhs)
                if m_or:
                    local_env[vname] = local_env.get(m_or.group(1)) or _eval_lua_expr(m_or.group(2), local_env)
                else:
                    local_env[vname] = _eval_lua_expr(rhs, local_env)
                i += 1
                continue

            # hl.bind(...)
            mb = re.match(r"^hl\.bind\s*\((.+)\)\s*$", raw)
            if mb:
                args = _split_lua_args(mb.group(1))
                if len(args) >= 2:
                    combo = _norm_bind_combo(_eval_lua_expr(args[0], local_env))
                    detail = _parse_lua_dsp_detail(args[1], local_env)
                    if combo and detail:
                        details[combo] = detail
            i += 1

    process_lines(text.splitlines(), env)
    return details


def _sway_expand_vars(text):
    """Expand Sway `set $var value` declarations across lines."""
    vars_map = {}
    out_lines = []
    for line in text.splitlines():
        m = re.match(r"^\s*set\s+(\$[A-Za-z0-9_]+)\s+(.+?)\s*$", line)
        if m:
            vname, vval = m.group(1), m.group(2)
            for k in sorted(vars_map, key=len, reverse=True):
                vval = vval.replace(k, vars_map[k])
            vars_map[vname] = vval
            out_lines.append(line)
            continue
        expanded = line
        if "$" in expanded and vars_map:
            for k in sorted(vars_map, key=len, reverse=True):
                if k in expanded:
                    expanded = expanded.replace(k, vars_map[k])
        out_lines.append(expanded)
    return "\n".join(out_lines)


def _split_combo_mods_key(combo):
    """Strictly split a shortcut combo into (mods, key). Returns (None, '') if any modifier is unknown."""
    mod_aliases = {
        "super": "SUPER", "mod4": "SUPER", "mod": "SUPER", "meta": "SUPER", "logo": "SUPER",
        "ctrl": "CTRL", "control": "CTRL",
        "alt": "ALT", "mod1": "ALT",
        "shift": "SHIFT",
    }
    raw = str(combo or "").strip()
    if not raw or "$" in raw:
        return None, ""
    parts = [p.strip() for p in re.split(r"\s*\+\s*", raw) if p.strip()]
    if not parts:
        return None, ""
    key = parts[-1]
    if not re.fullmatch(r"[A-Za-z0-9_:\-]{1,40}", key) or key.lower() in mod_aliases:
        return None, ""
    mods = []
    for p in parts[:-1]:
        m = mod_aliases.get(p.lower())
        if not m:
            return None, ""
        if m not in mods:
            mods.append(m)
    return mods, key


def _infer_editable_bind(comp, mods, key, action, detail, repeat=False, locked=False):
    """Losslessly map an active compositor bind to an editable plugin bind spec, or {} if unsupported."""
    if mods is None:
        return {}
    key = str(key or "").strip()
    if not key or "$" in key or not re.fullmatch(r"[A-Za-z0-9_:\-]{1,40}", key):
        return {}
    allowed = set(BIND_ACTIONS.get(comp, ()))
    norm_mods = [m for m in BIND_MODS if m in mods]
    act = str(action or "").strip().lower()
    det = str(detail or "").strip()
    det_low = det.lower()
    dir_map = {"left": "left", "l": "left", "right": "right", "r": "right", "up": "up", "u": "up", "down": "down", "d": "down"}

    e_act, e_arg = "", ""

    if comp == "hyprland":
        if act in ("exec_cmd", "exec"):
            if det and len(det) <= 240 and not any(ord(c) < 32 for c in det):
                e_act, e_arg = "exec", det
        elif act in ("close", "killactive"):
            e_act = "close"
        elif act == "fullscreen":
            if "maximized" in det_low or det_low == "1":
                e_act = "maximize"
            elif det_low in ("", "0", "toggle", "fullscreen", "fullscreen, toggle"):
                e_act = "fullscreen"
        elif act in ("float", "togglefloating"):
            if det_low in ("", "toggle"):
                e_act = "float"
        elif act == "pin":
            if det_low in ("", "toggle"):
                e_act = "pin"
        elif act in ("drag", "movewindow") and key.lower().startswith("mouse:"):
            e_act = "mouse_drag"
        elif act in ("resize", "resizewindow", "resizeactive"):
            if key.lower().startswith("mouse:") and (not det_low or act in ("resize", "resizewindow")):
                e_act = "mouse_resize"
            else:
                mx = re.search(r"x\s*=\s*(-?\d+)", det_low)
                my = re.search(r"y\s*=\s*(-?\d+)", det_low)
                if mx and my:
                    xv, yv = int(mx.group(1)), int(my.group(1))
                    if (xv, yv) == (-50, 0):
                        e_act = "resize_left"
                    elif (xv, yv) == (50, 0):
                        e_act = "resize_right"
                    elif (xv, yv) == (0, -50):
                        e_act = "resize_up"
                    elif (xv, yv) == (0, 50):
                        e_act = "resize_down"
                else:
                    mp = re.fullmatch(r"(-?\d+)\s+(-?\d+)", det_low)
                    if mp:
                        xv, yv = int(mp.group(1)), int(mp.group(2))
                        if (xv, yv) == (-50, 0):
                            e_act = "resize_left"
                        elif (xv, yv) == (50, 0):
                            e_act = "resize_right"
                        elif (xv, yv) == (0, -50):
                            e_act = "resize_up"
                        elif (xv, yv) == (0, 50):
                            e_act = "resize_down"
        elif act in ("focus", "movefocus"):
            if det_low in dir_map:
                e_act = "focus_" + dir_map[det_low]
            elif det_low.startswith("workspace "):
                ws = det_low.split()[-1]
                if ws in ("e+1", "+1"):
                    e_act = "ws_next"
                elif ws in ("e-1", "-1"):
                    e_act = "ws_prev"
                elif re.fullmatch(r"\d{1,2}", ws) and 1 <= int(ws) <= 20:
                    e_act, e_arg = "ws_switch", str(int(ws))
        elif act in ("move", "movewindow"):
            if det_low in dir_map:
                e_act = "move_" + dir_map[det_low]
            elif det_low.startswith("workspace "):
                ws = det_low.split()[-1]
                if re.fullmatch(r"\d{1,2}", ws) and 1 <= int(ws) <= 20:
                    e_act, e_arg = "ws_move", str(int(ws))
        elif act == "workspace":
            if det_low in ("e+1", "+1"):
                e_act = "ws_next"
            elif det_low in ("e-1", "-1"):
                e_act = "ws_prev"
            elif re.fullmatch(r"\d{1,2}", det_low) and 1 <= int(det_low) <= 20:
                e_act, e_arg = "ws_switch", str(int(det_low))
        elif act == "movetoworkspace":
            if re.fullmatch(r"\d{1,2}", det_low) and 1 <= int(det_low) <= 20:
                e_act, e_arg = "ws_move", str(int(det_low))
        elif act in ("toggle_special", "togglespecialworkspace"):
            if det_low == "magic":
                e_act = "special_ws"
        elif act == "exit":
            e_act = "exit"

    elif comp == "sway":
        if act == "exec":
            if det and len(det) <= 240 and not any(ord(c) < 32 for c in det):
                e_act, e_arg = "exec", det
        elif act == "kill" and not det_low:
            e_act = "close"
        elif act == "fullscreen" and det_low in ("", "toggle"):
            e_act = "fullscreen"
        elif act == "floating" and det_low == "toggle":
            e_act = "float"
        elif act == "focus" and det_low in dir_map:
            e_act = "focus_" + dir_map[det_low]
        elif act == "move":
            if det_low in dir_map:
                e_act = "move_" + dir_map[det_low]
            else:
                mw = re.fullmatch(r"container\s+to\s+workspace\s+(?:number\s+)?(\d{1,2})", det_low)
                if mw and 1 <= int(mw.group(1)) <= 20:
                    e_act, e_arg = "ws_move", str(int(mw.group(1)))
        elif act == "resize":
            if det_low == "shrink width 50px":
                e_act = "resize_left"
            elif det_low == "grow width 50px":
                e_act = "resize_right"
            elif det_low == "shrink height 50px":
                e_act = "resize_up"
            elif det_low == "grow height 50px":
                e_act = "resize_down"
        elif act == "workspace":
            if det_low == "next":
                e_act = "ws_next"
            elif det_low == "prev":
                e_act = "ws_prev"
            else:
                mw = re.fullmatch(r"(?:number\s+)?(\d{1,2})", det_low)
                if mw and 1 <= int(mw.group(1)) <= 20:
                    e_act, e_arg = "ws_switch", str(int(mw.group(1)))
        elif act == "reload" and not det_low:
            e_act = "reload"
        elif act == "exit" and not det_low:
            e_act = "exit"

    elif comp == "niri":
        exact_niri = {
            "close-window": "close",
            "fullscreen-window": "fullscreen",
            "toggle-window-floating": "float",
            "focus-column-left": "focus_left",
            "focus-column-right": "focus_right",
            "focus-window-up": "focus_up",
            "focus-window-down": "focus_down",
            "move-column-left": "move_left",
            "move-column-right": "move_right",
            "move-window-up": "move_up",
            "move-window-down": "move_down",
            "toggle-overview": "overview",
            "quit": "exit",
        }
        if act in exact_niri and not det_low:
            e_act = exact_niri[act]
        elif act in ("spawn", "spawn-sh"):
            if det and len(det) <= 240 and not any(ord(c) < 32 for c in det):
                e_act, e_arg = "exec", det
        elif act == "focus-workspace" and re.fullmatch(r"\d{1,2}", det_low) and 1 <= int(det_low) <= 20:
            e_act, e_arg = "ws_switch", str(int(det_low))
        elif act == "move-column-to-workspace" and re.fullmatch(r"\d{1,2}", det_low) and 1 <= int(det_low) <= 20:
            e_act, e_arg = "ws_move", str(int(det_low))

    elif comp == "mango":
        if act == "spawn":
            if det and len(det) <= 240 and "," not in det and not any(ord(c) < 32 for c in det):
                e_act, e_arg = "exec", det
        elif act == "killclient":
            e_act = "close"
        elif act == "togglefullscreen":
            e_act = "fullscreen"
        elif act == "togglefloating":
            e_act = "float"
        elif act == "focusdir" and det_low in ("left", "right", "up", "down"):
            e_act = "focus_" + det_low
        elif act == "move_client" and det_low in ("left", "right", "up", "down"):
            e_act = "move_" + det_low
        elif act == "view":
            mv = re.fullmatch(r"(\d{1,2})(?:,0)?", det_low)
            if mv and 1 <= int(mv.group(1)) <= 20:
                e_act, e_arg = "ws_switch", str(int(mv.group(1)))
        elif act == "tag":
            mv = re.fullmatch(r"(\d{1,2})(?:,0)?", det_low)
            if mv and 1 <= int(mv.group(1)) <= 20:
                e_act, e_arg = "ws_move", str(int(mv.group(1)))
        elif act == "toggleworkspaceoverview" and det_low in ("", "all"):
            e_act = "overview"
        elif act == "reload_config":
            e_act = "reload"
        elif act == "quit":
            e_act = "exit"

    elif comp == "umbriel":
        exact_umb = {
            "window-close": "close",
            "window-toggle-fullscreen": "fullscreen",
            "window-toggle-floating": "float",
            "window-toggle-pinned": "pin",
            "window-focus-left": "focus_left",
            "window-focus-right": "focus_right",
            "window-focus-up": "focus_up",
            "window-focus-down": "focus_down",
            "column-move-left": "move_left",
            "column-move-right": "move_right",
            "window-move-up": "move_up",
            "window-move-down": "move_down",
            "overview-toggle": "overview",
            "session-quit": "exit",
        }
        if act in exact_umb and not det_low:
            e_act = exact_umb[act]
        elif act == "spawn":
            if det and len(det) <= 240 and not any(ord(c) < 32 for c in det):
                e_act, e_arg = "exec", det
        elif act == "workspace-switch":
            mw = re.fullmatch(r"--index\s+(\d{1,2})", det_low)
            if mw and 1 <= int(mw.group(1)) <= 20:
                e_act, e_arg = "ws_switch", str(int(mw.group(1)))
        elif act == "window-move-to-workspace":
            mw = re.fullmatch(r"--index\s+(\d{1,2})", det_low)
            if mw and 1 <= int(mw.group(1)) <= 20:
                e_act, e_arg = "ws_move", str(int(mw.group(1)))

    if e_act and e_act in allowed:
        return {
            "editable": True,
            "mods": norm_mods,
            "key": key,
            "edit_action": e_act,
            "edit_arg": e_arg,
            "repeat": bool(repeat),
            "locked": bool(locked),
        }
    return {}


def _iter_sway_binds(main, ours):
    """Yield (flags_list, combo, rhs, in_mode) for bindsym lines in user's Sway config."""
    text = _sway_expand_vars(gather(main, r"\s*include\s+(.+)", ours))
    depth = 0
    for raw_line in text.splitlines():
        # Sway only treats `#` as a comment at the start of a line (not mid-line like `nixpkgs#hello`)
        line = raw_line.strip()
        if not line or line.startswith("#"):
            continue
        opens = closes = 0
        q2 = None
        j = 0
        while j < len(line):
            c = line[j]
            if q2:
                if c == "\\" and j + 1 < len(line):
                    j += 2
                    continue
                if c == q2:
                    q2 = None
                j += 1
                continue
            if c in ('"', "'"):
                q2 = c
            elif c == "{":
                opens += 1
            elif c == "}":
                closes += 1
            j += 1
        leading_close = 1 if line.startswith("}") else 0
        eff_depth = max(0, depth - leading_close)
        m = re.match(r"^bindsym\s+((?:--\S+\s+)*)(\S+)\s+(.+?)\s*$", line)
        if m:
            flags_list = m.group(1).split()
            yield flags_list, m.group(2), m.group(3), (eff_depth > 0)
        depth = max(0, depth + opens - closes)


def _parse_niri_binds(kb_blk):
    """Quote-aware parser for Niri `binds { ... }` entries. Yields (combo, attrs_hdr, body, complete)."""
    i, n = 0, len(kb_blk)
    while i < n:
        while i < n and kb_blk[i].isspace():
            i += 1
        if i >= n:
            break
        if kb_blk[i:i + 2] == "//":
            nl = kb_blk.find("\n", i)
            i = n if nl < 0 else nl + 1
            continue
        if kb_blk[i:i + 2] == "/*":
            end_c = kb_blk.find("*/", i + 2)
            i = n if end_c < 0 else end_c + 2
            continue
        start = i
        quote = None
        brace_pos = -1
        while i < n:
            ch = kb_blk[i]
            if quote:
                if ch == "\\" and i + 1 < n:
                    i += 2
                    continue
                if ch == quote:
                    quote = None
                i += 1
                continue
            if ch == '"':
                quote = ch
                i += 1
                continue
            if ch == "{":
                brace_pos = i
                i += 1
                break
            if ch == "\n":
                i += 1
                break
            i += 1
        if brace_pos < 0:
            continue
        header = kb_blk[start:brace_pos].strip()
        body_start = i
        depth = 1
        quote = None
        while i < n and depth > 0:
            ch = kb_blk[i]
            if quote:
                if ch == "\\" and i + 1 < n:
                    i += 2
                    continue
                if ch == quote:
                    quote = None
                i += 1
                continue
            if ch == '"':
                quote = ch
            elif ch == "{":
                depth += 1
            elif ch == "}":
                depth -= 1
                if depth == 0:
                    body = kb_blk[body_start:i].strip()
                    i += 1
                    break
            i += 1
        else:
            continue
        if not header or header.startswith("/-"):
            continue
        hm = re.match(r"^([A-Za-z0-9_+]+)(.*)$", header)
        if not hm:
            continue
        combo, attrs_hdr = hm.group(1), hm.group(2)
        semi_count = 0
        last_semi = -1
        quote = None
        k = 0
        while k < len(body):
            ch = body[k]
            if quote:
                if ch == "\\" and k + 1 < len(body):
                    k += 2
                    continue
                if ch == quote:
                    quote = None
                k += 1
                continue
            if ch == '"':
                quote = ch
            elif ch == ";":
                semi_count += 1
                last_semi = k
            k += 1
        if quote is not None:
            yield combo, attrs_hdr, body, False
            continue
        if semi_count == 1 and body[last_semi + 1:].strip() == "":
            body = body[:last_semi].strip()
            complete = True
        elif semi_count == 0:
            complete = True
        else:
            complete = False
        yield combo, attrs_hdr, body, complete


def _parse_niri_quoted_args(rest):
    """Parse strictly quoted KDL string arguments; returns list of strings or None if extra tokens exist."""
    args = []
    i, n = 0, len(rest)
    while i < n:
        while i < n and rest[i].isspace():
            i += 1
        if i >= n:
            break
        if rest[i] != '"':
            return None
        i += 1
        buf = []
        closed = False
        while i < n:
            ch = rest[i]
            if ch == "\\" and i + 1 < n:
                nxt = rest[i + 1]
                buf.append({'"': '"', "\\": "\\", "n": "\n", "t": "\t"}.get(nxt, nxt))
                i += 2
                continue
            if ch == '"':
                closed = True
                i += 1
                break
            buf.append(ch)
            i += 1
        if not closed:
            return None
        args.append("".join(buf))
    return args if args else None


def existing_binds(comp, main, ours):
    out = []
    if comp == "hyprland":
        try:
            r = subprocess.run(["hyprctl", "binds", "-j"], capture_output=True, text=True, timeout=3)
            if r.returncode == 0 and r.stdout.strip().startswith("["):
                lua_details = hypr_lua_bind_details(main) if main.suffix == ".lua" else {}
                for b in json.loads(r.stdout):
                    mask = int(b.get("modmask") or 0)
                    mods = []
                    if mask & 64:
                        mods.append("SUPER")
                    if mask & 4:
                        mods.append("CTRL")
                    if mask & 8:
                        mods.append("ALT")
                    if mask & 1:
                        mods.append("SHIFT")
                    key = str(b.get("key") or "")
                    if not key:
                        continue
                    submap = str(b.get("submap") or "").strip()
                    disp = str(b.get("dispatcher") or "")
                    arg = str(b.get("arg") or "")
                    desc = str(b.get("description") or "").strip()
                    combo = " + ".join(mods + [key])
                    if disp.startswith("HL.Dispatcher(") and disp.endswith(")"):
                        disp = disp[14:-1]
                        if re.fullmatch(r"\d+", arg):
                            arg = lua_details.get(_norm_bind_combo(combo), "")
                    item = {
                        "combo": combo,
                        "action": disp,
                        "detail": desc or arg,
                    }
                    # Never offer editing for submap binds (editing writes a global bind)
                    if not submap:
                        item.update(_infer_editable_bind(
                            comp, mods, key, disp, arg,
                            repeat=bool(b.get("repeat")),
                            locked=bool(b.get("locked")),
                        ))
                    out.append(item)
                return out[:120]
        except Exception:
            pass
    elif comp == "sway":
        for flags_list, combo, rhs, in_mode in _iter_sway_binds(main, ours):
            act = rhs.split()[0]
            rest = rhs[len(act):].strip()
            mods, key = _split_combo_mods_key(combo)
            item = {"combo": combo, "action": act, "detail": rest}
            only_supported_flags = all(f == "--locked" for f in flags_list)
            if not in_mode and only_supported_flags:
                item.update(_infer_editable_bind(comp, mods, key, act, rest, locked="--locked" in flags_list))
            out.append(item)
    elif comp == "mango":
        # MangoWC refuses duplicate keybinds in `mango -p`, so active binds are read-only
        text = gather(main, r"\s*source(?:-optional)?\s*=\s*(.+)", ours)
        for m in re.finditer(r"(?m)^\s*bind\s*=\s*([^,\n]+),([^,\n]+),([^,\n]+),?(.*)$", text):
            mod_raw, key, act, det = m.group(1).strip(), m.group(2).strip(), m.group(3).strip(), m.group(4).strip()
            combo = key if mod_raw.lower() == "none" else (mod_raw + " + " + key)
            out.append({"combo": combo, "action": act, "detail": det})
    elif comp == "niri":
        kb_blk = block(niri_text(main, ours), "binds") or ""
        for combo, attrs_hdr, body, complete in _parse_niri_binds(kb_blk):
            mods, key = _split_combo_mods_key(combo)
            act_tok = body.split()[0] if body else ""
            rest = body[len(act_tok):].strip() if act_tok else ""
            is_repeat = "repeat=false" not in attrs_hdr
            is_locked = "allow-when-locked=true" in attrs_hdr
            det = rest
            parse_ok = complete
            if act_tok == "spawn":
                sp_args = _parse_niri_quoted_args(rest)
                if sp_args is not None:
                    det = shlex.join(sp_args)
                else:
                    det = rest
                    parse_ok = False
            elif act_tok == "spawn-sh":
                sh_args = _parse_niri_quoted_args(rest)
                if sh_args is not None and len(sh_args) == 1:
                    det = sh_args[0]
                else:
                    det = rest
                    parse_ok = False
            item = {"combo": combo, "action": act_tok, "detail": det}
            if parse_ok:
                item.update(_infer_editable_bind(comp, mods, key, act_tok, det, repeat=is_repeat, locked=is_locked))
            out.append(item)
    elif comp == "umbriel":
        kb = toml_merged(main, ours).get("keybinds", {})
        if isinstance(kb, dict):
            for combo, val in kb.items():
                raw_act = val.get("action", "") if isinstance(val, dict) else str(val)
                raw_act = str(raw_act).strip()
                parts = raw_act.split(None, 1)
                act_tok = parts[0] if parts else ""
                det = parts[1].strip() if len(parts) > 1 else ""
                if isinstance(val, dict) and val.get("command") and not det:
                    det = str(val.get("command")).strip()
                # Umbriel keybinds repeat by default unless explicitly set to false
                is_repeat = bool(val.get("repeat", True)) if isinstance(val, dict) else True
                is_locked = bool(val.get("allow_when_locked", False)) if isinstance(val, dict) else False
                mods, key = _split_combo_mods_key(combo)
                item = {"combo": str(combo), "action": act_tok, "detail": det}
                item.update(_infer_editable_bind(comp, mods, key, act_tok, det, repeat=is_repeat, locked=is_locked))
                out.append(item)
    return out[:120]


def render_binds(comp, binds, ours, main=None):
    if not binds:
        return ""
    if comp == "hyprland":
        if ours.suffix == ".lua":
            lines = []
            for b in binds:
                combo = " + ".join(b["mods"] + [b["key"]])
                act, arg = b["action"], b["arg"]
                dsp = {
                    "exec": "hl.dsp.exec_cmd(%s)" % json.dumps(arg, ensure_ascii=False),
                    "close": "hl.dsp.window.close()",
                    "fullscreen": 'hl.dsp.window.fullscreen({ action = "toggle" })',
                    "maximize": 'hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" })',
                    "float": 'hl.dsp.window.float({ action = "toggle" })',
                    "pin": 'hl.dsp.window.pin({ action = "toggle" })',
                    "focus_left": 'hl.dsp.focus({ direction = "left" })',
                    "focus_right": 'hl.dsp.focus({ direction = "right" })',
                    "focus_up": 'hl.dsp.focus({ direction = "up" })',
                    "focus_down": 'hl.dsp.focus({ direction = "down" })',
                    "move_left": 'hl.dsp.window.move({ direction = "l" })',
                    "move_right": 'hl.dsp.window.move({ direction = "r" })',
                    "move_up": 'hl.dsp.window.move({ direction = "u" })',
                    "move_down": 'hl.dsp.window.move({ direction = "d" })',
                    "resize_left": "hl.dsp.window.resize({ x = -50, y = 0, relative = true })",
                    "resize_right": "hl.dsp.window.resize({ x = 50, y = 0, relative = true })",
                    "resize_up": "hl.dsp.window.resize({ x = 0, y = -50, relative = true })",
                    "resize_down": "hl.dsp.window.resize({ x = 0, y = 50, relative = true })",
                    "ws_switch": "hl.dsp.focus({ workspace = %s })" % json.dumps(arg, ensure_ascii=False),
                    "ws_move": "hl.dsp.window.move({ workspace = %s })" % json.dumps(arg, ensure_ascii=False),
                    "ws_next": 'hl.dsp.focus({ workspace = "e+1" })',
                    "ws_prev": 'hl.dsp.focus({ workspace = "e-1" })',
                    "special_ws": 'hl.dsp.workspace.toggle_special({ name = "magic" })',
                    "mouse_drag": "hl.dsp.window.drag()",
                    "mouse_resize": "hl.dsp.window.resize()",
                    "reload": 'hl.dsp.exec_cmd("hyprctl reload")',
                    "exit": 'hl.dsp.exec_cmd("hyprctl dispatch exit")',
                }[act]
                opts = []
                if act in ("mouse_drag", "mouse_resize") or b["key"].lower().startswith("mouse:"):
                    opts.append("mouse = true")
                if b["repeat"]:
                    opts.append("repeating = true")
                if b["locked"]:
                    opts.append("locked = true")
                combo_js = json.dumps(combo, ensure_ascii=False)
                rep = b.get("replaces")
                if isinstance(rep, dict) and rep.get("key"):
                    old_combo = " + ".join((rep.get("mods") or []) + [rep["key"]])
                    if old_combo.lower() != combo.lower():
                        lines.append("hl.unbind(%s)" % json.dumps(old_combo, ensure_ascii=False))
                lines.append("hl.unbind(%s)" % combo_js)
                if opts:
                    lines.append("hl.bind(%s, %s, { %s })" % (combo_js, dsp, ", ".join(opts)))
                else:
                    lines.append("hl.bind(%s, %s)" % (combo_js, dsp))
            return "\n" + "\n".join(lines) + "\n"
        lines = []
        for b in binds:
            is_mouse = b["action"] in ("mouse_drag", "mouse_resize") or b["key"].lower().startswith("mouse:")
            kw = "bindm" if is_mouse else ("bind" + ("e" if b["repeat"] else "") + ("l" if b["locked"] else ""))
            mods = " ".join(b["mods"])
            act, arg = b["action"], b["arg"]
            rhs = {
                "exec": "exec, " + arg,
                "close": "killactive,",
                "fullscreen": "fullscreen, 0",
                "maximize": "fullscreen, 1",
                "float": "togglefloating,",
                "pin": "pin,",
                "focus_left": "movefocus, l",
                "focus_right": "movefocus, r",
                "focus_up": "movefocus, u",
                "focus_down": "movefocus, d",
                "move_left": "movewindow, l",
                "move_right": "movewindow, r",
                "move_up": "movewindow, u",
                "move_down": "movewindow, d",
                "resize_left": "resizeactive, -50 0",
                "resize_right": "resizeactive, 50 0",
                "resize_up": "resizeactive, 0 -50",
                "resize_down": "resizeactive, 0 50",
                "ws_switch": "workspace, " + arg,
                "ws_move": "movetoworkspace, " + arg,
                "ws_next": "workspace, e+1",
                "ws_prev": "workspace, e-1",
                "special_ws": "togglespecialworkspace, magic",
                "mouse_drag": "movewindow",
                "mouse_resize": "resizewindow",
                "reload": "exec, hyprctl reload",
                "exit": "exit,",
            }[act]
            rep = b.get("replaces")
            if isinstance(rep, dict) and rep.get("key"):
                old_mods = " ".join(rep.get("mods") or [])
                if old_mods != mods or rep["key"].lower() != b["key"].lower():
                    lines.append("unbind = %s, %s" % (old_mods, rep["key"]))
            lines.append("unbind = %s, %s" % (mods, b["key"]))
            lines.append("%s = %s, %s, %s" % (kw, mods, b["key"], rhs))
        return "\n".join(lines) + "\n"

    if comp == "mango":
        lines = []
        for b in binds:
            mods = "+".join(b["mods"]) if b["mods"] else "none"
            act, arg = b["action"], b["arg"]
            rhs = {
                "exec": "spawn," + arg,
                "close": "killclient,",
                "fullscreen": "togglefullscreen,",
                "float": "togglefloating,",
                "focus_left": "focusdir,left",
                "focus_right": "focusdir,right",
                "focus_up": "focusdir,up",
                "focus_down": "focusdir,down",
                "move_left": "move_client,left",
                "move_right": "move_client,right",
                "move_up": "move_client,up",
                "move_down": "move_client,down",
                "ws_switch": "view,%s,0" % arg,
                "ws_move": "tag,%s,0" % arg,
                "overview": "toggleworkspaceoverview,all",
                "reload": "reload_config",
                "exit": "quit",
            }[act]
            lines.append("bind=%s,%s,%s" % (mods, b["key"], rhs))
        return "\n".join(lines) + "\n"

    if comp == "sway":
        mod_map = {"SUPER": "Mod4", "CTRL": "Control", "ALT": "Mod1", "SHIFT": "Shift"}
        sway_existing = {}
        if main is not None:
            for flist, raw_c, _rhs, in_mode in _iter_sway_binds(main, ours):
                if in_mode:
                    continue
                nc = _norm_bind_combo(raw_c)
                if nc:
                    sway_existing.setdefault(nc, []).append((flist, raw_c))
        emitted_unbinds = set()
        lines = []

        def emit_unbindsym(norm_c):
            entries = sway_existing.get(norm_c)
            if entries:
                for flist, raw_c in entries:
                    fstr = (" " + " ".join(flist)) if flist else ""
                    cmd = "unbindsym%s %s" % (fstr, raw_c)
                    if cmd not in emitted_unbinds:
                        emitted_unbinds.add(cmd)
                        lines.append(cmd)

        for b in binds:
            combo = "+".join([mod_map[m] for m in b["mods"]] + [b["key"]])
            flags = " --locked" if b["locked"] else ""
            act, arg = b["action"], b["arg"]
            rhs = {
                "exec": "exec " + arg,
                "close": "kill",
                "fullscreen": "fullscreen toggle",
                "float": "floating toggle",
                "focus_left": "focus left",
                "focus_right": "focus right",
                "focus_up": "focus up",
                "focus_down": "focus down",
                "move_left": "move left",
                "move_right": "move right",
                "move_up": "move up",
                "move_down": "move down",
                "resize_left": "resize shrink width 50px",
                "resize_right": "resize grow width 50px",
                "resize_up": "resize shrink height 50px",
                "resize_down": "resize grow height 50px",
                "ws_switch": "workspace number " + arg,
                "ws_move": "move container to workspace number " + arg,
                "ws_next": "workspace next",
                "ws_prev": "workspace prev",
                "reload": "reload",
                "exit": "exit",
            }[act]
            rep = b.get("replaces")
            if isinstance(rep, dict) and rep.get("key"):
                old_combo = "+".join([mod_map[m] for m in (rep.get("mods") or []) if m in mod_map] + [rep["key"]])
                emit_unbindsym(_norm_bind_combo(old_combo))
            target_norm = _norm_bind_combo(combo)
            if target_norm in sway_existing:
                emit_unbindsym(target_norm)
            lines.append("bindsym%s %s %s" % (flags, combo, rhs))
        return "\n".join(lines) + "\n"

    if comp == "umbriel":
        mod_map = {"SUPER": "Mod", "CTRL": "Ctrl", "ALT": "Alt", "SHIFT": "Shift"}
        lines = ["\n[keybinds]"]
        for b in binds:
            combo = "+".join([mod_map[m] for m in b["mods"]] + [b["key"]])
            act, arg = b["action"], b["arg"]
            rhs = {
                "exec": "spawn " + arg,
                "close": "window-close",
                "fullscreen": "window-toggle-fullscreen",
                "float": "window-toggle-floating",
                "pin": "window-toggle-pinned",
                "focus_left": "window-focus-left",
                "focus_right": "window-focus-right",
                "focus_up": "window-focus-up",
                "focus_down": "window-focus-down",
                "move_left": "column-move-left",
                "move_right": "column-move-right",
                "move_up": "window-move-up",
                "move_down": "window-move-down",
                "ws_switch": "workspace-switch --index " + arg,
                "ws_move": "window-move-to-workspace --index " + arg,
                "overview": "overview-toggle",
                "exit": "session-quit",
            }[act]
            parts = ["action = %s" % json.dumps(rhs, ensure_ascii=False), "repeat = %s" % ("true" if b["repeat"] else "false")]
            if b["locked"]:
                parts.append("allow_when_locked = true")
            lines.append("%s = { %s }" % (json.dumps(combo, ensure_ascii=False), ", ".join(parts)))
        return "\n".join(lines) + "\n"

    # Niri KDL
    mod_map = {"SUPER": "Mod", "CTRL": "Ctrl", "ALT": "Alt", "SHIFT": "Shift"}
    lines = ["binds {"]
    for b in binds:
        combo = "+".join([mod_map[m] for m in b["mods"]] + [b["key"]])
        attrs = []
        if not b["repeat"]:
            attrs.append("repeat=false")
        if b["locked"]:
            attrs.append("allow-when-locked=true")
        attr_s = (" " + " ".join(attrs)) if attrs else ""
        act, arg = b["action"], b["arg"]
        rhs = {
            "exec": "spawn-sh %s" % json.dumps(arg, ensure_ascii=False),
            "close": "close-window",
            "fullscreen": "fullscreen-window",
            "float": "toggle-window-floating",
            "focus_left": "focus-column-left",
            "focus_right": "focus-column-right",
            "focus_up": "focus-window-up",
            "focus_down": "focus-window-down",
            "move_left": "move-column-left",
            "move_right": "move-column-right",
            "move_up": "move-window-up",
            "move_down": "move-window-down",
            "ws_switch": "focus-workspace " + arg,
            "ws_move": "move-column-to-workspace " + arg,
            "overview": "toggle-overview",
            "exit": "quit",
        }[act]
        lines.append("    %s%s { %s; }" % (combo, attr_s, rhs))
    lines.append("}")
    return "\n".join(lines) + "\n"


def aspect_label(w, h):
    if not w or not h:
        return ""
    r = float(w) / float(h)
    for target, label in (
        (16 / 9, "16:9"),
        (16 / 10, "16:10"),
        (21 / 9, "21:9"),
        (64 / 27, "21:9"),
        (43 / 18, "21:9"),
        (32 / 9, "32:9"),
        (4 / 3, "4:3"),
        (5 / 4, "5:4"),
        (3 / 2, "3:2"),
    ):
        if abs(r - target) < 0.03:
            return label
    g = math.gcd(int(w), int(h))
    return "%d:%d" % (int(w) // g, int(h) // g)


def _dedup_modes(raw_modes):
    seen = set()
    modes = []
    for w, h, hz in raw_modes:
        w, h = int(w), int(h)
        hz = round(float(hz), 3)
        if w < 320 or h < 200 or hz < 24:
            continue
        sig = (w, h, hz)
        if sig in seen:
            continue
        seen.add(sig)
        modes.append({"width": w, "height": h, "refresh": hz, "aspect": aspect_label(w, h)})
    modes.sort(key=lambda m: (-m["width"] * m["height"], -m["width"], -m["refresh"]))
    return modes


def _transform_to_int(t):
    if isinstance(t, int):
        return t % 8
    s = re.sub(r"[\s_\-]+", "", str(t or "").strip().lower())
    return {
        "normal": 0, "0": 0,
        "90": 1, "1": 1,
        "180": 2, "2": 2,
        "270": 3, "3": 3,
        "flipped": 4, "4": 4,
        "flipped90": 5, "5": 5,
        "flipped180": 6, "6": 6,
        "flipped270": 7, "7": 7,
    }.get(s, 0)


def detect_monitors(comp):
    monitors = []
    if comp == "hyprland":
        try:
            r = subprocess.run(["hyprctl", "monitors", "-j"], capture_output=True, text=True, timeout=3)
            if r.returncode == 0 and r.stdout.strip().startswith("["):
                for m in json.loads(r.stdout):
                    if m.get("disabled"):
                        continue
                    raw_modes = []
                    for ms in m.get("availableModes") or []:
                        mm = re.match(r"(\d+)x(\d+)@([\d.]+)", str(ms))
                        if mm:
                            raw_modes.append((int(mm.group(1)), int(mm.group(2)), float(mm.group(3))))
                    w, h = int(m.get("width") or 0), int(m.get("height") or 0)
                    if not (w and h):
                        continue
                    hz = round(float(m.get("refreshRate") or 60.0), 3)
                    raw_modes.append((w, h, hz))
                    monitors.append({
                        "name": str(m.get("name") or ""),
                        "width": w,
                        "height": h,
                        "refresh": hz,
                        "x": int(m.get("x") or 0),
                        "y": int(m.get("y") or 0),
                        "scale": round(float(m.get("scale") or 1.0), 2),
                        "transform": _transform_to_int(m.get("transform", 0)),
                        "aspect": aspect_label(w, h),
                        "modes": _dedup_modes(raw_modes),
                    })
                return [m for m in monitors if m["name"]]
        except Exception:
            pass
    elif comp == "niri":
        try:
            r = subprocess.run(["niri", "msg", "-j", "outputs"], capture_output=True, text=True, timeout=3)
            if r.returncode == 0 and r.stdout.strip().startswith("{"):
                for name, info in json.loads(r.stdout).items():
                    raw_modes = []
                    cur_w, cur_h, cur_hz = 0, 0, 60.0
                    cur_idx = info.get("current_mode")
                    for idx, md in enumerate(info.get("modes") or []):
                        mw, mh = int(md.get("width") or 0), int(md.get("height") or 0)
                        mhz = round(float(md.get("refresh_rate") or 60000) / 1000.0, 3)
                        raw_modes.append((mw, mh, mhz))
                        if idx == cur_idx:
                            cur_w, cur_h, cur_hz = mw, mh, mhz
                    if not (cur_w and cur_h):
                        continue
                    logical = info.get("logical") or {}
                    monitors.append({
                        "name": str(name),
                        "width": cur_w,
                        "height": cur_h,
                        "refresh": cur_hz,
                        "x": int(logical.get("x") or 0),
                        "y": int(logical.get("y") or 0),
                        "scale": round(float(logical.get("scale") or 1.0), 2),
                        "transform": _transform_to_int(logical.get("transform", 0)),
                        "aspect": aspect_label(cur_w, cur_h),
                        "modes": _dedup_modes(raw_modes),
                    })
                return monitors
        except Exception:
            pass
    elif comp == "sway":
        try:
            r = subprocess.run(["swaymsg", "-t", "get_outputs"], capture_output=True, text=True, timeout=3)
            if r.returncode == 0 and r.stdout.strip().startswith("["):
                for o in json.loads(r.stdout):
                    if not o.get("active", True):
                        continue
                    raw_modes = []
                    for md in o.get("modes") or []:
                        raw_modes.append((int(md.get("width") or 0), int(md.get("height") or 0), float(md.get("refresh") or 60000) / 1000.0))
                    cm = o.get("current_mode") or {}
                    w, h = int(cm.get("width") or 0), int(cm.get("height") or 0)
                    if not (w and h):
                        continue
                    hz = round(float(cm.get("refresh") or 60000) / 1000.0, 3)
                    raw_modes.append((w, h, hz))
                    rect = o.get("rect") or {}
                    monitors.append({
                        "name": str(o.get("name") or ""),
                        "width": w,
                        "height": h,
                        "refresh": hz,
                        "x": int(rect.get("x") or 0),
                        "y": int(rect.get("y") or 0),
                        "scale": round(float(o.get("scale") or 1.0), 2),
                        "transform": _transform_to_int(o.get("transform", 0)),
                        "aspect": aspect_label(w, h),
                        "modes": _dedup_modes(raw_modes),
                    })
                return [m for m in monitors if m["name"]]
        except Exception:
            pass

    # Fallback via wlr-randr --json (MangoWC, Umbriel, etc.)
    if shutil.which("wlr-randr"):
        try:
            r = subprocess.run(["wlr-randr", "--json"], capture_output=True, text=True, timeout=3)
            if r.returncode == 0 and r.stdout.strip().startswith("["):
                for o in json.loads(r.stdout):
                    if not o.get("enabled", True):
                        continue
                    raw_modes = []
                    cur_w, cur_h, cur_hz = 0, 0, 60.0
                    for md in o.get("modes") or []:
                        mw, mh = int(md.get("width") or 0), int(md.get("height") or 0)
                        mhz = round(float(md.get("refresh") or 60.0), 3)
                        raw_modes.append((mw, mh, mhz))
                        if md.get("current"):
                            cur_w, cur_h, cur_hz = mw, mh, mhz
                    if not (cur_w and cur_h):
                        continue
                    pos = o.get("position") or {}
                    monitors.append({
                        "name": str(o.get("name") or ""),
                        "width": cur_w,
                        "height": cur_h,
                        "refresh": cur_hz,
                        "x": int(pos.get("x") or 0),
                        "y": int(pos.get("y") or 0),
                        "scale": round(float(o.get("scale") or 1.0), 2),
                        "transform": _transform_to_int(o.get("transform", 0)),
                        "aspect": aspect_label(cur_w, cur_h),
                        "modes": _dedup_modes(raw_modes),
                    })
                return [m for m in monitors if m["name"]]
        except Exception:
            pass
    return monitors


def clean_monitor_entry(name, item):
    if not re.fullmatch(r"[A-Za-z0-9_.\-]{1,64}", str(name)):
        raise ValueError("invalid monitor name: " + str(name))
    if not isinstance(item, dict):
        raise ValueError("invalid monitor config")
    w = int(round(max(320, min(15360, float(item.get("width", 1920))))))
    h = int(round(max(200, min(8640, float(item.get("height", 1080))))))
    hz = round(max(24.0, min(600.0, float(item.get("refresh", 60.0)))), 3)
    sc = round(max(0.5, min(4.0, float(item.get("scale", 1.0)))), 2)
    tr = int(item.get("transform", 0)) % 8
    entry = {"width": w, "height": h, "refresh": hz, "scale": sc, "transform": tr}
    if item.get("x") is not None and item.get("y") is not None:
        entry["x"] = int(round(max(-65536, min(65536, float(item["x"])))))
        entry["y"] = int(round(max(-65536, min(65536, float(item["y"])))))
    if item.get("custom"):
        entry["custom"] = True
    return entry


def _gather_hypr_lua(path, skip, seen=None):
    """Expand require(...) / dofile(...) in Hyprland Lua config, skipping our own file."""
    seen = seen if seen is not None else set()
    path = path.resolve()
    if path in seen or path == skip.resolve():
        return ""
    seen.add(path)
    out = []
    for line in read(path).splitlines():
        stripped = line.strip()
        if stripped.startswith("--"):
            continue
        m = re.search(r'\brequire\s*\(\s*["\']([^"\']+)["\']\s*\)', line)
        if m:
            rel = m.group(1).replace(".", "/")
            for cand in (path.parent / (rel + ".lua"), path.parent / rel / "init.lua"):
                if cand.exists():
                    out.append(_gather_hypr_lua(cand, skip, seen))
                    break
            continue
        m2 = re.search(r'\bdofile\s*\(\s*["\']([^"\']+)["\']\s*\)', line)
        if m2:
            target = Path(os.path.expandvars(os.path.expanduser(m2.group(1))))
            cand = target if target.is_absolute() else (path.parent / target)
            if cand.exists():
                out.append(_gather_hypr_lua(cand, skip, seen))
            continue
        out.append(line)
    return "\n".join(out)


def hypr_existing_monitor_extras(main, ours, name):
    """Extract extra monitor options (vrr, bitdepth, mirror, cm, etc.) from user's Hyprland config."""
    skip_keys = {"output", "mode", "position", "scale", "transform", "disabled"}
    if ours.suffix == ".lua":
        text = _gather_hypr_lua(main, ours)
        exact, fallback = [], []
        for m in re.finditer(r"hl\.monitor\s*\(\s*\{", text):
            depth, i = 1, m.end()
            while i < len(text) and depth:
                depth += {"{": 1, "}": -1}.get(text[i], 0)
                i += 1
            body = text[m.end():i - 1]
            out_m = re.search(r'\boutput\s*=\s*["\']([^"\']*)["\']', body)
            out_name = out_m.group(1) if out_m else ""
            if out_name not in (name, ""):
                continue
            extras = []
            clean_body = "\n".join(_strip_lua_comment(l) for l in body.splitlines())
            for item in _split_lua_args(clean_body):
                kv = re.match(r"^([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.+)$", item.strip(), re.S)
                if kv and kv.group(1) not in skip_keys:
                    extras.append("%s = %s" % (kv.group(1), kv.group(2).strip()))
            if out_name == name:
                exact = extras
            elif out_name == "" and not fallback:
                fallback = extras
        return exact or fallback

    text = gather(main, r"\s*source\s*=\s*(.+)", ours)
    exact, fallback = [], []
    for raw_line in text.splitlines():
        line = re.sub(r"#.*$", "", raw_line).strip()
        m = re.match(r"^monitor\s*=\s*(.+)$", line)
        if not m:
            continue
        parts = [p.strip() for p in m.group(1).split(",")]
        if len(parts) < 4:
            continue
        out_name = parts[0]
        if out_name not in (name, ""):
            continue
        extras = []
        i = 4
        while i + 1 < len(parts):
            k, v = parts[i], parts[i + 1]
            if k not in ("transform", "disable"):
                extras.append((k, v))
            i += 2
        if out_name == name:
            exact = extras
        elif out_name == "" and not fallback:
            fallback = extras
    return exact or fallback


def render_monitors(comp, monitors, main, ours):
    if not monitors:
        return ""
    tr_names = {
        0: "normal", 1: "90", 2: "180", 3: "270",
        4: "flipped", 5: "flipped-90", 6: "flipped-180", 7: "flipped-270",
    }

    def fmt_hz(hz):
        r = round(float(hz), 3)
        return str(int(round(r))) if abs(r - round(r)) < 0.0005 else ("%.3f" % r).rstrip("0").rstrip(".")

    if comp == "hyprland":
        if ours.suffix == ".lua":
            blocks = []
            for name, m in monitors.items():
                pos = "%dx%d" % (m["x"], m["y"]) if ("x" in m and "y" in m) else "auto"
                fields = [
                    "  output = %s," % json.dumps(name, ensure_ascii=False),
                    '  mode = "%dx%d@%s",' % (m["width"], m["height"], fmt_hz(m["refresh"])),
                    '  position = "%s",' % pos,
                    "  scale = %s," % m["scale"],
                ]
                if m["transform"]:
                    fields.append("  transform = %d," % m["transform"])
                for extra in hypr_existing_monitor_extras(main, ours, name):
                    fields.append("  %s," % extra)
                blocks.append("hl.monitor({\n%s\n})" % "\n".join(fields))
            return "\n" + "\n".join(blocks) + "\n"
        lines = []
        for name, m in monitors.items():
            pos = "%dx%d" % (m["x"], m["y"]) if ("x" in m and "y" in m) else "auto"
            line = "monitor = %s, %dx%d@%s, %s, %s" % (name, m["width"], m["height"], fmt_hz(m["refresh"]), pos, m["scale"])
            if m["transform"]:
                line += ", transform, %d" % m["transform"]
            for k, v in hypr_existing_monitor_extras(main, ours, name):
                line += ", %s, %s" % (k, v)
            lines.append(line)
        return "\n".join(lines) + "\n"

    if comp == "mango":
        lines = []
        for name, m in monitors.items():
            parts = [
                "name:%s" % name,
                "width:%d" % m["width"],
                "height:%d" % m["height"],
                "refresh:%s" % fmt_hz(m["refresh"]),
            ]
            if "x" in m and "y" in m:
                parts.append("x:%d" % m["x"])
                parts.append("y:%d" % m["y"])
            parts.append("scale:%s" % m["scale"])
            parts.append("rr:%d" % m["transform"])
            if m.get("custom"):
                parts.append("custom:1")
            lines.append("monitor_rule=" + ",".join(parts))
        return "\n".join(lines) + "\n"

    if comp == "sway":
        lines = []
        for name, m in monitors.items():
            custom_flag = "--custom " if m.get("custom") else ""
            line = "output %s mode %s%dx%d@%sHz scale %s transform %s" % (
                name, custom_flag, m["width"], m["height"], fmt_hz(m["refresh"]), m["scale"], tr_names[m["transform"]]
            )
            if "x" in m and "y" in m:
                line += " pos %d %d" % (m["x"], m["y"])
            lines.append(line)
        return "\n".join(lines) + "\n"

    if comp == "umbriel":
        blocks = []
        for name, m in monitors.items():
            lines = [
                "\n[output.%s]" % json.dumps(name, ensure_ascii=False),
                'mode = "%dx%d@%s"' % (m["width"], m["height"], fmt_hz(m["refresh"])),
                "scale = %s" % m["scale"],
            ]
            if "x" in m and "y" in m:
                lines.append("position = [%d, %d]" % (m["x"], m["y"]))
            if m["transform"]:
                lines.append('transform = "%s"' % tr_names[m["transform"]])
            blocks.append("\n".join(lines) + "\n")
        return "".join(blocks)

    # Niri KDL
    blocks = []
    for name, m in monitors.items():
        mode_prefix = "custom=true " if m.get("custom") else ""
        b_lines = [
            '    mode %s"%dx%d@%.3f"' % (mode_prefix, m["width"], m["height"], m["refresh"]),
            "    scale %s" % m["scale"],
        ]
        if "x" in m and "y" in m:
            b_lines.append("    position x=%d y=%d" % (m["x"], m["y"]))
        if m["transform"]:
            b_lines.append('    transform "%s"' % tr_names[m["transform"]])
        blocks.append('output %s {\n%s\n}' % (json.dumps(name, ensure_ascii=False), "\n".join(b_lines)))
    return "\n".join(blocks) + "\n"


def paths(comp):
    if comp == "hyprland":
        d = CONF / "hypr"
        lua = (d / "hyprland.lua").exists()
        return d / ("hyprland.lua" if lua else "hyprland.conf"), d / (NAME.replace("-", "_") + (".lua" if lua else ".conf"))
    if comp == "niri":
        main = Path(os.environ.get("NIRI_CONFIG") or CONF / "niri/config.kdl")
        return main, main.parent / (NAME + ".kdl")
    main = CONF / {"sway": "sway/config", "mango": "mango/config.conf", "umbriel": "umbriel/config.toml"}[comp]
    return main, main.parent / (NAME + {"sway": ".sway", "mango": ".conf", "umbriel": ".toml"}[comp])


def normalize_color(value):
    s = str(value).strip()
    m = re.fullmatch(r"rgba\(\s*([0-9A-Fa-f]{8})\s*\)", s)
    if m:
        return "#" + m.group(1).lower()
    m = re.fullmatch(r"rgb\(\s*([0-9A-Fa-f]{6})\s*\)", s)
    if m:
        return "#" + m.group(1).lower() + "ff"
    m = re.fullmatch(r"#?([0-9A-Fa-f]{6})([0-9A-Fa-f]{2})?", s)
    if m:
        return "#" + m.group(1).lower() + (m.group(2).lower() if m.group(2) else "ff")
    m = re.fullmatch(r"#([0-9A-Fa-f]{3})([0-9A-Fa-f])?", s)
    if m:
        rgb = "".join(c * 2 for c in m.group(1))
        a = (m.group(2) * 2) if m.group(2) else "ff"
        return "#" + (rgb + a).lower()
    m = re.fullmatch(r"0[xX]([0-9A-Fa-f]{8})", s)
    if m:
        return "#" + m.group(1).lower()
    raise ValueError("invalid color: " + s)


def hypr_raw_color_to_hex(raw):
    """Hyprland descriptions/getoption report colors as AARRGGBB (optionally with ' 0deg')."""
    tok = str(raw).strip().split()[0]
    if tok.startswith(("#", "rgba(", "rgb(")):
        return normalize_color(tok)
    if tok.startswith(("0x", "0X")):
        tok = tok[2:]
    if re.fullmatch(r"[0-9A-Fa-f]{8}", tok):
        # AARRGGBB -> #RRGGBBAA
        return "#" + (tok[2:8] + tok[0:2]).lower()
    if re.fullmatch(r"[0-9A-Fa-f]{6}", tok):
        return "#" + tok.lower() + "ff"
    return normalize_color(tok)


def hex_to_hypr_rgba(hex_color):
    c = normalize_color(hex_color)
    return "rgba(%s)" % c[1:]


def hex_to_0x_rgba(hex_color):
    c = normalize_color(hex_color)
    return "0x%s" % c[1:]


def clean(key, value):
    spec = KEYS[key]
    kind = spec[0]
    if kind is bool:
        if isinstance(value, str):
            return value.strip().lower() not in ("0", "false", "no", "off", "disabled", "")
        return bool(value)
    if kind == "color":
        return normalize_color(value)
    if kind == "enum":
        s = str(value).strip()
        if s not in spec[1]:
            raise ValueError("bad value for %s: %s" % (key, s))
        return s
    if kind is str:
        s = str(value).strip()
        if not re.fullmatch(r"[A-Za-z0-9_:,()+\-./ ]{0,160}", s) or (key == "kb_layout" and not s):
            raise ValueError("bad value for " + key)
        return s
    return kind(round(max(spec[1], min(spec[2], float(value))), 4))


def onoff(v, yes="enabled", no="disabled"):
    return yes if v else no


# ---------- reading ----------
def read(path):
    try:
        return path.read_text()
    except OSError:
        return ""


def gather(path, pattern, skip, seen=None):
    """Config text with includes expanded in place, without our own file."""
    seen = seen if seen is not None else set()
    path = path.resolve()
    if path in seen or path == skip.resolve():
        return ""
    seen.add(path)
    out = []
    for line in read(path).splitlines():
        m = re.match(pattern, line)
        if m:
            target = os.path.expandvars(os.path.expanduser(m.group(1).strip().strip("\"'")))
            for p in sorted(path.parent.glob(target) if not os.path.isabs(target) else Path("/").glob(target[1:])):
                out.append(gather(p, pattern, skip, seen))
        else:
            out.append(line)
    return "\n".join(out)


def _strip_kdl_comments(text):
    """Remove KDL // line comments and /* ... */ block comments outside quoted and raw strings."""
    out = []
    i, n = 0, len(text)
    while i < n:
        ch = text[i]
        # KDL raw string: r"...", r#"..."#, #"..."#
        if ch == "#" or (
            ch == "r"
            and i + 1 < n
            and text[i + 1] in ('"', "#")
            and (i == 0 or not (text[i - 1].isalnum() or text[i - 1] in "_-"))
        ):
            j = i + 1 if ch == "r" else i
            hashes = 0
            while j < n and text[j] == "#":
                hashes += 1
                j += 1
            if j < n and text[j] == '"':
                delim = '"' + ("#" * hashes)
                end_raw = text.find(delim, j + 1)
                end_idx = n if end_raw < 0 else end_raw + len(delim)
                out.append(text[i:end_idx])
                i = end_idx
                continue
        # Regular KDL quoted string: "..."
        if ch == '"':
            j = i + 1
            while j < n:
                if text[j] == "\\" and j + 1 < n:
                    j += 2
                    continue
                if text[j] == '"':
                    j += 1
                    break
                j += 1
            out.append(text[i:j])
            i = j
            continue
        # Line comment: // ...
        if ch == "/" and i + 1 < n and text[i + 1] == "/":
            nl = text.find("\n", i + 2)
            if nl < 0:
                break
            out.append("\n")
            i = nl + 1
            continue
        # Block comment: /* ... */ (nested in KDL)
        if ch == "/" and i + 1 < n and text[i + 1] == "*":
            depth = 1
            j = i + 2
            while j < n and depth > 0:
                if text[j:j + 2] == "/*":
                    depth += 1
                    j += 2
                elif text[j:j + 2] == "*/":
                    depth -= 1
                    j += 2
                else:
                    if text[j] == "\n":
                        out.append("\n")
                    j += 1
            out.append(" ")
            i = j
            continue
        out.append(ch)
        i += 1
    return "".join(out)


def niri_text(main, ours):
    text = gather(main, r'\s*include\s+(?:optional=true\s+)?("[^"]+")', ours)
    stripped = _strip_kdl_comments(text)
    return "\n".join(l for l in stripped.splitlines() if not l.strip().startswith("/-"))


def block(text, name):
    """Body of the last `name { ... }` node, ignoring braces inside KDL strings and raw strings."""
    found = None
    n = len(text)
    for m in re.finditer(r"(?<![\w-])" + re.escape(name) + r"\s*\{", text):
        depth, i = 1, m.end()
        while i < n and depth:
            ch = text[i]
            # KDL raw string: r"...", r#"..."#, #"..."#
            if ch == "#" or (ch == "r" and i + 1 < n and text[i + 1] in ('"', "#")):
                j = i + 1 if ch == "r" else i
                hashes = 0
                while j < n and text[j] == "#":
                    hashes += 1
                    j += 1
                if j < n and text[j] == '"':
                    delim = '"' + ("#" * hashes)
                    end_raw = text.find(delim, j + 1)
                    i = n if end_raw < 0 else end_raw + len(delim)
                    continue
            # Regular KDL quoted string: "..."
            if ch == '"':
                i += 1
                while i < n:
                    if text[i] == "\\" and i + 1 < n:
                        i += 2
                        continue
                    if text[i] == '"':
                        i += 1
                        break
                    i += 1
                continue
            if ch == "{":
                depth += 1
            elif ch == "}":
                depth -= 1
                if depth == 0:
                    found = text[m.end():i]
                    break
            i += 1
    return found


def niri_current(main, ours):
    t = niri_text(main, ours)
    out = {}

    def num(body, name):
        m = re.search(r"(?<![\w-])" + re.escape(name) + r'\s+"?(-?[\d.]+)', body or "")
        return float(m.group(1)) if m else None

    def word(body, name):
        m = re.search(r"(?<![\w-])" + re.escape(name) + r'\s+"([^"]*)"', body or "")
        return m.group(1) if m else None

    def flag(body, name):
        return bool(re.search(r"(?<![\w-])" + re.escape(name) + r"(?![\w-])(?!\s+false)", body or ""))

    def has_false(body, name):
        return bool(re.search(r"(?<![\w-])" + re.escape(name) + r"\s+false(?![\w-])", body or ""))

    layout = block(t, "layout") or ""
    out["gaps_in"] = num(layout, "gaps")
    out["niri_center_focused_column"] = word(layout, "center-focused-column")
    out["niri_always_center_single"] = flag(layout, "always-center-single-column")
    out["niri_empty_ws_above_first"] = flag(layout, "empty-workspace-above-first")
    out["niri_default_column_display"] = word(layout, "default-column-display")
    dcw = block(layout, "default-column-width")
    if dcw is not None:
        out["scrolling_column_width"] = num(dcw, "proportion")

    border = block(layout, "border")
    if border is not None:
        out["border"] = 0 if flag(border, "off") else num(border, "width")
        out["col_active_border"] = word(border, "active-color")
        out["col_inactive_border"] = word(border, "inactive-color")
        out["col_urgent_border"] = word(border, "urgent-color")

    fring = block(layout, "focus-ring")
    if fring is not None:
        out["focus_ring"] = not flag(fring, "off")
        out["focus_ring_width"] = num(fring, "width")
        out["focus_ring_active_color"] = word(fring, "active-color")
        out["focus_ring_inactive_color"] = word(fring, "inactive-color")

    sh = block(layout, "shadow")
    if sh is not None:
        out["shadows"] = flag(sh, "on") and not flag(sh, "off")
        out["shadow_range"] = num(sh, "softness")
        out["shadow_spread"] = num(sh, "spread")
        out["shadow_color"] = word(sh, "color")
        out["shadow_draw_behind"] = flag(sh, "draw-behind-window")
        mo = re.search(r"offset\b[^\n]*", sh)
        if mo:
            mx = re.search(r"x=(-?\d+)", mo.group(0))
            my = re.search(r"y=(-?\d+)", mo.group(0))
            if mx:
                out["shadow_offset_x"] = int(mx.group(1))
            if my:
                out["shadow_offset_y"] = int(my.group(1))

    struts = block(layout, "struts")
    if struts is not None:
        for side in ("top", "bottom", "left", "right"):
            v = num(struts, side)
            if v is not None:
                out["niri_strut_" + side] = v

    tab = block(layout, "tab-indicator")
    if tab is not None:
        out["niri_tab_indicator"] = not flag(tab, "off")
        out["niri_tab_hide_single"] = flag(tab, "hide-when-single-tab")
        out["niri_tab_place_within"] = flag(tab, "place-within-column")
        out["niri_tab_position"] = word(tab, "position")
        out["niri_tab_width"] = num(tab, "width")
        out["niri_tab_gap"] = num(tab, "gap")
        out["niri_tab_gaps_between"] = num(tab, "gaps-between-tabs")
        out["niri_tab_corner_radius"] = num(tab, "corner-radius")

    out["radius"] = num(t, "geometry-corner-radius")
    out["niri_prefer_no_csd"] = flag(t, "prefer-no-csd")

    anims = block(t, "animations")
    if anims is not None:
        out["animations"] = not flag(anims, "off")
        out["niri_anim_slowdown"] = num(anims, "slowdown")

    ov = block(t, "overview")
    if ov is not None:
        out["niri_overview_zoom"] = num(ov, "zoom")
        out["niri_overview_backdrop"] = word(ov, "backdrop-color")

    hko = block(t, "hotkey-overlay")
    if hko is not None:
        out["niri_hotkey_overlay_skip"] = flag(hko, "skip-at-startup")

    cur_blk = block(t, "cursor")
    if cur_blk is not None:
        out["cursor_theme"] = word(cur_blk, "xcursor-theme")
        out["cursor_size"] = num(cur_blk, "xcursor-size")
        out["cursor_hide_on_key_press"] = flag(cur_blk, "hide-when-typing")
        ms = num(cur_blk, "hide-after-inactive-ms")
        if ms is not None:
            out["cursor_inactive_timeout"] = round(ms / 1000.0)

    inp = block(t, "input") or ""
    if inp:
        out["follow_mouse"] = flag(inp, "focus-follows-mouse")
        out["warp_mouse_to_focus"] = flag(inp, "warp-mouse-to-focus")
        out["niri_disable_power_key"] = flag(inp, "disable-power-key-handling")

    keyboard = block(inp, "keyboard") or block(t, "keyboard") or ""
    xkb = block(keyboard, "xkb") or ""
    for key, name in (("kb_layout", "layout"), ("kb_variant", "variant"), ("kb_model", "model"),
                      ("kb_options", "options"), ("kb_rules", "rules")):
        out[key] = word(xkb, name)
    out["repeat_rate"] = num(keyboard, "repeat-rate")
    out["repeat_delay"] = num(keyboard, "repeat-delay")
    if keyboard:
        out["numlock_by_default"] = flag(keyboard, "numlock")
        out["niri_track_layout"] = word(keyboard, "track-layout")

    pad = block(inp, "touchpad") if inp else block(t, "touchpad")
    if pad is not None:
        out["tp_disable"] = flag(pad, "off")
        out["tp_tap"] = flag(pad, "tap")
        out["tp_tap_and_drag"] = not has_false(pad, "drag")
        out["tp_drag_lock"] = flag(pad, "drag-lock")
        out["tp_natural"] = flag(pad, "natural-scroll")
        out["tp_dwt"] = flag(pad, "dwt")
        out["tp_dwtp"] = flag(pad, "dwtp")
        out["tp_scroll_factor"] = num(pad, "scroll-factor")
        out["tp_clickfinger"] = word(pad, "click-method") == "clickfinger"
        out["tp_middle_emulation"] = flag(pad, "middle-emulation")
        tbm = word(pad, "tap-button-map")
        out["tp_tap_button_map"] = {"left-right-middle": "lrm", "left-middle-right": "lmr"}.get(tbm, tbm)
        out["tp_left_handed"] = flag(pad, "left-handed")
        out["tp_disabled_on_ext_mouse"] = flag(pad, "disabled-on-external-mouse")
        out["tp_accel_speed"] = num(pad, "accel-speed")
        out["tp_flat"] = word(pad, "accel-profile") == "flat"

    mouse = block(inp, "mouse") if inp else block(t, "mouse")
    if mouse is not None:
        out["mouse_natural"] = flag(mouse, "natural-scroll")
        out["mouse_speed"] = num(mouse, "accel-speed") if num(mouse, "accel-speed") is not None else 0.0
        out["mouse_flat"] = word(mouse, "accel-profile") == "flat"
        out["mouse_left_handed"] = flag(mouse, "left-handed")
        out["mouse_middle_emulation"] = flag(mouse, "middle-emulation")
        out["scroll_factor"] = num(mouse, "scroll-factor")
        out["scroll_button"] = num(mouse, "scroll-button")
        out["scroll_button_lock"] = flag(mouse, "scroll-button-lock")
    return out


def toml_merged(main, ours):
    import tomllib

    def merge(a, b):
        for k, v in b.items():
            a[k] = merge(a[k], v) if isinstance(v, dict) and isinstance(a.get(k), dict) else v
        return a

    def load(path, depth=0):
        if depth > 8 or path.resolve() == ours.resolve() or not path.exists():
            return {}
        data = tomllib.loads(path.read_text())
        inc = data.pop("include", {})
        result = {}
        for f in inc.get("files", []) + inc.get("optional", {}).get("files", []):
            p = Path(os.path.expandvars(os.path.expanduser(f)))
            merge(result, load(p if p.is_absolute() else path.parent / p, depth + 1))
        return merge(result, data)

    return load(main)


def hypr_descriptions():
    """Fetch all Hyprland options + current values in a single fast call (~13ms)."""
    try:
        r = subprocess.run(["hyprctl", "descriptions", "-j"], capture_output=True, text=True, timeout=4)
        if r.returncode == 0 and r.stdout.strip().startswith("["):
            return {item["name"]: item for item in json.loads(r.stdout) if "name" in item}
    except Exception:
        pass
    return None


def _parse_hypr_val(key, v):
    if v is None:
        return None
    if isinstance(v, str) and v in ("[[EMPTY]]", "[[Auto]]"):
        return ""
    if key in ("gaps_in", "gaps_out", "float_gaps"):
        return str(v).split()[0]
    if key == "mouse_flat":
        return str(v) == "flat"
    if key == "follow_mouse":
        return str(v) not in ("0", "False", "false")
    if key == "tp_drag_lock":
        return str(v) not in ("0", "False", "false")
    if KEYS[key][0] == "color":
        return hypr_raw_color_to_hex(v)
    return v


def current(comp, main, ours, hypr_desc=None):
    out = {}
    if comp == "hyprland":
        if hypr_desc:
            for key, option in HYPR.items():
                if option in hypr_desc and "current" in hypr_desc[option]:
                    try:
                        out[key] = _parse_hypr_val(key, hypr_desc[option]["current"])
                    except ValueError:
                        pass
        else:
            for key, option in HYPR.items():
                try:
                    data = json.loads(subprocess.run(["hyprctl", "getoption", option, "-j"], capture_output=True, text=True, timeout=3).stdout)
                except Exception:
                    continue
                for field in ("int", "float", "bool", "str", "custom", "css"):
                    if field in data:
                        try:
                            out[key] = _parse_hypr_val(key, data[field])
                        except ValueError:
                            pass
                        break
    elif comp == "mango":
        pairs = dict(re.findall(r"(?m)^\s*(\w+)\s*=\s*([^#\n]*?)\s*$", gather(main, r"\s*source(?:-optional)?\s*=\s*(.+)", ours)))
        for key, names in MANGO.items():
            if names[0] in pairs:
                raw = pairs[names[0]].strip()
                if key == "mouse_flat":
                    out[key] = raw == "1"
                else:
                    out[key] = raw
    elif comp == "sway":
        text = gather(main, r"\s*include\s+(.+)", ours)
        for key, form in SWAY.items():
            prefix = form.split("{")[0].rstrip(' "')
            if key == "cursor_inactive_timeout":
                rx = r"(?m)^\s*seat\s+\*\s+hide_cursor\s+(\d+)\s*$"
            else:
                rx = r"(?m)^\s*" + re.escape(prefix) + r'\s+"?([^"\n#]+?)"?\s*$'
            found = re.findall(rx, text)
            if found:
                v = found[-1].strip()
                if key == "mouse_flat" or key == "tp_flat":
                    out[key] = v == "flat"
                elif key == "tp_clickfinger":
                    out[key] = v == "clickfinger"
                elif key == "cursor_inactive_timeout":
                    try:
                        out[key] = round(float(v) / 1000.0)
                    except ValueError:
                        pass
                elif key == "xwayland_enabled":
                    out[key] = v != "disable"
                elif KEYS[key][0] is bool:
                    out[key] = v in ("enabled", "enable", "yes", "on", "true", "1")
                else:
                    out[key] = v
    elif comp == "umbriel":
        data = toml_merged(main, ours)
        for key, dotted in UMBRIEL.items():
            node = data
            for part in dotted.split("."):
                node = node.get(part) if isinstance(node, dict) else None
            if node is not None:
                if key == "mouse_flat":
                    out[key] = node == "flat"
                elif key == "follow_mouse":
                    out[key] = node != "off"
                elif key == "cursor_inactive_timeout":
                    out[key] = round(float(node) / 1000.0)
                else:
                    out[key] = node
    else:
        out = niri_current(main, ours)

    result = {}
    for key, v in out.items():
        if v is None or key not in KEYS:
            continue
        try:
            result[key] = clean(key, v)
        except ValueError:
            pass
    return result


# ---------- writing ----------
def render(comp, state, main, ours):
    note = "Written by the Compositor Settings plugin for Serpantinum"
    binds = state.get("__binds") or []
    monitors = state.get("__monitors") or {}
    opts = {k: v for k, v in state.items() if k not in ("__binds", "__monitors")}
    if comp == "hyprland":
        def val(k, v):
            if k == "mouse_flat":
                return "flat" if v else "adaptive"
            if k in ("follow_mouse", "tp_drag_lock"):
                return int(v)
            if KEYS[k][0] == "color":
                return hex_to_hypr_rgba(v)
            return v

        if ours.suffix == ".conf":
            lines = ["# " + note]
            for k, v in opts.items():
                rv = val(k, v)
                lines.append("%s = %s" % (HYPR[k], str(rv).lower() if isinstance(rv, bool) else rv))
            return "\n".join(lines) + "\n" + render_monitors(comp, monitors, main, ours) + render_binds(comp, binds, ours, main)

        tree = {}
        for k, v in opts.items():
            parts = re.split(r"[:.]", HYPR[k].replace("-", "_"))
            *parents, leaf = parts
            node = tree
            for p in parents:
                node = node.setdefault(p, {})
            node[leaf] = val(k, v)

        def lua(x, pad):
            if isinstance(x, dict):
                return "{\n" + "".join("%s  %s = %s,\n" % (pad, k, lua(v, pad + "  ")) for k, v in x.items()) + pad + "}"
            return json.dumps(x, ensure_ascii=False)
        head = "-- %s\n" % note
        cfg = ("hl.config(%s)\n" % lua(tree, "")) if tree else ""
        return head + cfg + render_monitors(comp, monitors, main, ours) + render_binds(comp, binds, ours, main)

    if comp == "mango":
        lines = ["# " + note]
        for k, v in opts.items():
            if k == "mouse_flat":
                v = 1 if v else 2
            elif KEYS[k][0] == "color":
                v = hex_to_0x_rgba(v)
            elif isinstance(v, bool):
                v = int(v)
            lines += ["%s=%s" % (n, v) for n in MANGO[k]]
        return "\n".join(lines) + "\n" + render_monitors(comp, monitors, main, ours) + render_binds(comp, binds, ours, main)

    if comp == "sway":
        lines = ["# " + note]
        for k, v in opts.items():
            if k in ("mouse_flat", "tp_flat"):
                v = "flat" if v else "adaptive"
            elif k == "tp_clickfinger":
                v = "clickfinger" if v else "button_areas"
            elif k == "cursor_inactive_timeout":
                v = int(v) * 1000
            elif k == "xwayland_enabled":
                v = "enable" if v else "disable"
            elif k in ("follow_mouse", "sway_ws_back_and_forth", "sway_show_marks"):
                v = onoff(v, "yes", "no")
            elif k == "cursor_hide_on_key_press":
                v = "enable" if v else "disable"
            elif isinstance(v, bool):
                v = onoff(v)
            lines.append(SWAY[k].format(v))
        return "\n".join(lines) + "\n" + render_monitors(comp, monitors, main, ours) + render_binds(comp, binds, ours, main)

    if comp == "umbriel":
        tables = {}
        for k, v in opts.items():
            table, leaf = UMBRIEL[k].rsplit(".", 1)
            if k == "mouse_flat":
                v = "flat" if v else "adaptive"
            elif k == "follow_mouse":
                v = "sloppy" if v else "off"
            elif k == "cursor_inactive_timeout":
                v = int(v) * 1000
            tables.setdefault(table, []).append("%s = %s" % (leaf, json.dumps(v, ensure_ascii=False)))
        return "# %s\n" % note + "".join("\n[%s]\n%s\n" % (t, "\n".join(v)) for t, v in tables.items()) + render_monitors(comp, monitors, main, ours) + render_binds(comp, binds, ours, main)

    # --- Niri KDL ---
    state = opts
    out = ["// " + note]
    text = niri_text(main, ours)
    cur = niri_current(main, ours)

    layout = []
    if "gaps_in" in state:
        layout.append("gaps %d" % state["gaps_in"])
    if "niri_center_focused_column" in state:
        layout.append('center-focused-column "%s"' % state["niri_center_focused_column"])
    if "niri_always_center_single" in state:
        layout.append("always-center-single-column" if state["niri_always_center_single"] else "always-center-single-column false")
    if "niri_empty_ws_above_first" in state:
        layout.append("empty-workspace-above-first" if state["niri_empty_ws_above_first"] else "empty-workspace-above-first false")
    if "niri_default_column_display" in state:
        layout.append('default-column-display "%s"' % state["niri_default_column_display"])
    if "scrolling_column_width" in state:
        layout.append("default-column-width { proportion %s; }" % state["scrolling_column_width"])

    if any(k in state for k in ("border", "col_active_border", "col_inactive_border", "col_urgent_border")):
        b_lines = []
        bw = state.get("border", cur.get("border"))
        if bw == 0:
            b_lines.append("off")
        else:
            b_lines.append("on")
            if bw is not None:
                b_lines.append("width %d" % bw)
            for k, prop in (("col_active_border", "active-color"), ("col_inactive_border", "inactive-color"), ("col_urgent_border", "urgent-color")):
                cv = state.get(k, cur.get(k))
                if cv:
                    b_lines.append('%s "%s"' % (prop, cv))
        layout.append("border {\n        %s\n    }" % "\n        ".join(b_lines))

    if any(k in state for k in ("focus_ring", "focus_ring_width", "focus_ring_active_color", "focus_ring_inactive_color")):
        fr_lines = []
        fr_on = state.get("focus_ring", cur.get("focus_ring", True))
        if not fr_on:
            fr_lines.append("off")
        else:
            fr_lines.append("on")
            fw = state.get("focus_ring_width", cur.get("focus_ring_width"))
            if fw is not None:
                fr_lines.append("width %d" % fw)
            for k, prop in (("focus_ring_active_color", "active-color"), ("focus_ring_inactive_color", "inactive-color")):
                cv = state.get(k, cur.get(k))
                if cv:
                    fr_lines.append('%s "%s"' % (prop, cv))
        layout.append("focus-ring {\n        %s\n    }" % "\n        ".join(fr_lines))

    if any(k in state for k in ("shadows", "shadow_range", "shadow_spread", "shadow_offset_x", "shadow_offset_y", "shadow_color", "shadow_draw_behind")):
        s_lines = []
        sh_on = state.get("shadows", cur.get("shadows", True))
        s_lines.append("on" if sh_on else "off")
        if sh_on:
            for k, prop in (("shadow_range", "softness"), ("shadow_spread", "spread")):
                sv = state.get(k, cur.get(k))
                if sv is not None:
                    s_lines.append("%s %d" % (prop, sv))
            ox = state.get("shadow_offset_x", cur.get("shadow_offset_x"))
            oy = state.get("shadow_offset_y", cur.get("shadow_offset_y"))
            if ox is not None or oy is not None:
                s_lines.append("offset x=%d y=%d" % (ox or 0, oy or 0))
            sc = state.get("shadow_color", cur.get("shadow_color"))
            if sc:
                s_lines.append('color "%s"' % sc)
            if "shadow_draw_behind" in state:
                s_lines.append("draw-behind-window true" if state["shadow_draw_behind"] else "draw-behind-window false")
            elif cur.get("shadow_draw_behind"):
                s_lines.append("draw-behind-window true")
        layout.append("shadow {\n        %s\n    }" % "\n        ".join(s_lines))

    if any(k.startswith("niri_strut_") for k in state):
        st_lines = []
        for side in ("top", "bottom", "left", "right"):
            sv = state.get("niri_strut_" + side, cur.get("niri_strut_" + side))
            if sv is not None:
                st_lines.append("%s %d" % (side, sv))
        if st_lines:
            layout.append("struts {\n        %s\n    }" % "\n        ".join(st_lines))

    if any(k.startswith("niri_tab_") for k in state):
        t_lines = []
        t_on = state.get("niri_tab_indicator", cur.get("niri_tab_indicator", True))
        if not t_on:
            t_lines.append("off")
        else:
            if "niri_tab_hide_single" in state:
                t_lines.append("hide-when-single-tab" if state["niri_tab_hide_single"] else "hide-when-single-tab false")
            elif cur.get("niri_tab_hide_single"):
                t_lines.append("hide-when-single-tab")
            if "niri_tab_place_within" in state:
                t_lines.append("place-within-column" if state["niri_tab_place_within"] else "place-within-column false")
            elif cur.get("niri_tab_place_within"):
                t_lines.append("place-within-column")
            pos = state.get("niri_tab_position", cur.get("niri_tab_position"))
            if pos:
                t_lines.append('position "%s"' % pos)
            for k, prop in (("niri_tab_width", "width"), ("niri_tab_gap", "gap"),
                            ("niri_tab_gaps_between", "gaps-between-tabs"), ("niri_tab_corner_radius", "corner-radius")):
                tv = state.get(k, cur.get(k))
                if tv is not None:
                    t_lines.append("%s %d" % (prop, tv))
        layout.append("tab-indicator {\n        %s\n    }" % "\n        ".join(t_lines))

    if layout:
        out.append("layout {\n    " + "\n    ".join(layout) + "\n}")

    if "radius" in state:
        out.append("window-rule {\n    geometry-corner-radius %d\n    clip-to-geometry true\n}" % state["radius"])
    for key, focused in (("active_opacity", "true"), ("inactive_opacity", "false")):
        if key in state:
            out.append("window-rule {\n    match is-focused=%s\n    opacity %s\n}" % (focused, state[key]))

    if "animations" in state or "niri_anim_slowdown" in state:
        a_lines = []
        if "animations" in state:
            a_lines.append(onoff(state["animations"], "on", "off"))
        if "niri_anim_slowdown" in state:
            a_lines.append("slowdown %s" % state["niri_anim_slowdown"])
        out.append("animations {\n    " + "\n    ".join(a_lines) + "\n}")

    if "niri_overview_zoom" in state or "niri_overview_backdrop" in state:
        o_lines = []
        if "niri_overview_zoom" in state:
            o_lines.append("zoom %s" % state["niri_overview_zoom"])
        if "niri_overview_backdrop" in state:
            o_lines.append('backdrop-color "%s"' % state["niri_overview_backdrop"])
        out.append("overview {\n    " + "\n    ".join(o_lines) + "\n}")

    if "niri_hotkey_overlay_skip" in state:
        out.append("hotkey-overlay {\n    %s\n}" % ("skip-at-startup" if state["niri_hotkey_overlay_skip"] else "skip-at-startup false"))

    if "niri_prefer_no_csd" in state:
        out.append("prefer-no-csd" if state["niri_prefer_no_csd"] else "prefer-no-csd false")

    if any(k in state for k in ("cursor_theme", "cursor_size", "cursor_inactive_timeout", "cursor_hide_on_key_press")):
        c_lines = []
        ct = state.get("cursor_theme", cur.get("cursor_theme"))
        if ct:
            c_lines.append('xcursor-theme "%s"' % ct)
        cs = state.get("cursor_size", cur.get("cursor_size"))
        if cs is not None:
            c_lines.append("xcursor-size %d" % cs)
        if "cursor_hide_on_key_press" in state:
            c_lines.append("hide-when-typing" if state["cursor_hide_on_key_press"] else "hide-when-typing false")
        elif cur.get("cursor_hide_on_key_press"):
            c_lines.append("hide-when-typing")
        cit = state.get("cursor_inactive_timeout", cur.get("cursor_inactive_timeout"))
        if cit:
            c_lines.append("hide-after-inactive-ms %d" % (int(cit) * 1000))
        if c_lines:
            out.append("cursor {\n    " + "\n    ".join(c_lines) + "\n}")

    inputs = []
    input_top = []
    if "follow_mouse" in state:
        if state["follow_mouse"]:
            input_top.append("focus-follows-mouse")
        elif cur.get("follow_mouse"):
            raise RuntimeError("niri does not accept 'focus-follows-mouse false'; remove that line from your config.kdl")
    if "warp_mouse_to_focus" in state:
        if state["warp_mouse_to_focus"]:
            input_top.append("warp-mouse-to-focus")
        elif cur.get("warp_mouse_to_focus"):
            raise RuntimeError("niri does not accept 'warp-mouse-to-focus false'; remove that line from your config.kdl")
    if "niri_disable_power_key" in state:
        input_top.append("disable-power-key-handling" if state["niri_disable_power_key"] else "disable-power-key-handling false")

    def keep(body, names):
        return [l.strip() for l in (body or "").splitlines() if l.strip() and l.split()[0].rstrip(";") not in names]

    if any(k.startswith(("kb_", "repeat_")) or k in ("numlock_by_default", "niri_track_layout") for k in state):
        kb = block(text, "keyboard") or ""
        xkb = block(kb, "xkb")
        rest = keep(kb.replace("xkb {%s}" % xkb, "") if xkb is not None else kb,
                    ("repeat-rate", "repeat-delay", "numlock", "track-layout"))
        xlines = keep(xkb, ("layout", "variant", "model", "options", "rules"))
        for key, name in (("kb_layout", "layout"), ("kb_variant", "variant"), ("kb_model", "model"),
                          ("kb_options", "options"), ("kb_rules", "rules")):
            v = state.get(key, cur.get(key))
            if v:
                xlines.append('%s "%s"' % (name, v))
        for key, name in (("repeat_rate", "repeat-rate"), ("repeat_delay", "repeat-delay")):
            v = state.get(key, cur.get(key))
            if v is not None:
                rest.append("%s %d" % (name, v))
        if "numlock_by_default" in state:
            rest.append("numlock" if state["numlock_by_default"] else "numlock false")
        elif cur.get("numlock_by_default"):
            rest.append("numlock")
        tl = state.get("niri_track_layout", cur.get("niri_track_layout"))
        if tl:
            rest.append('track-layout "%s"' % tl)
        if xlines:
            rest.append("xkb {\n            %s\n        }" % "\n            ".join(xlines))
        inputs.append(("keyboard", rest))

    tp_map = {
        "tp_disable": "off", "tp_tap": "tap", "tp_tap_and_drag": "drag", "tp_drag_lock": "drag-lock",
        "tp_natural": "natural-scroll", "tp_dwt": "dwt", "tp_dwtp": "dwtp", "tp_scroll_factor": "scroll-factor",
        "tp_clickfinger": "click-method", "tp_middle_emulation": "middle-emulation",
        "tp_tap_button_map": "tap-button-map", "tp_left_handed": "left-handed",
        "tp_disabled_on_ext_mouse": "disabled-on-external-mouse",
        "tp_accel_speed": "accel-speed", "tp_flat": "accel-profile",
    }
    if any(k in state for k in tp_map):
        lines = keep(block(text, "touchpad"), tuple(tp_map.values()))
        for key, name in tp_map.items():
            v = state.get(key, cur.get(key))
            if v is None:
                continue
            if key in ("tp_scroll_factor", "tp_accel_speed"):
                lines.append("%s %s" % (name, v))
            elif key == "tp_flat":
                lines.append('%s "%s"' % (name, "flat" if v else "adaptive"))
            elif key == "tp_clickfinger":
                lines.append('%s "%s"' % (name, "clickfinger" if v else "button-areas"))
            elif key == "tp_tap_button_map":
                niri_tbm = {"lrm": "left-right-middle", "lmr": "left-middle-right"}.get(v, v)
                lines.append('%s "%s"' % (name, niri_tbm))
            elif key == "tp_tap_and_drag":
                if not v:
                    lines.append("drag false")
            elif v:
                lines.append(name)
        inputs.append(("touchpad", lines))

    ms_map = {
        "mouse_natural": "natural-scroll", "mouse_speed": "accel-speed", "mouse_flat": "accel-profile",
        "mouse_left_handed": "left-handed", "mouse_middle_emulation": "middle-emulation",
        "scroll_factor": "scroll-factor", "scroll_button": "scroll-button", "scroll_button_lock": "scroll-button-lock",
    }
    if any(k in state for k in ms_map):
        lines = keep(block(text, "mouse"), tuple(ms_map.values()))
        for key, name in ms_map.items():
            v = state.get(key, cur.get(key))
            if v is None:
                continue
            if key in ("mouse_speed", "scroll_factor"):
                lines.append("%s %s" % (name, v))
            elif key == "scroll_button":
                if v:
                    lines.append("%s %d" % (name, v))
            elif key == "mouse_flat":
                lines.append('%s "%s"' % (name, "flat" if v else "adaptive"))
            elif v:
                lines.append(name)
        inputs.append(("mouse", lines))

    if inputs or input_top:
        body = "".join("    %s\n" % l for l in input_top)
        body += "".join("    %s {\n%s    }\n" % (s, "".join("        %s\n" % l for l in ls)) for s, ls in inputs)
        out.append("input {\n" + body + "}")
    if monitors:
        out.append(render_monitors(comp, monitors, main, ours).rstrip("\n"))
    if binds:
        out.append(render_binds(comp, binds, ours, main).rstrip("\n"))
    return "\n".join(out) + "\n"


def with_include(comp, text, ours):
    if ours.name in text or (comp == "hyprland" and ours.suffix == ".lua" and '"%s"' % ours.stem in text):
        return text
    if comp == "umbriel":
        m = re.search(r"(?ms)^\[include\][^\[]*?^\s*files\s*=\s*\[(.*?)\]", text)
        if not m:
            if re.search(r"(?m)^\[include", text):
                raise RuntimeError('add "%s" to include.files in config.toml' % ours.name)
            return text.rstrip() + '\n\n[include]\nfiles = ["%s"]\n' % ours.name
        body = m.group(1).rstrip().rstrip(",")
        body = (body + "," if body.strip() else "") + '\n  "%s",\n' % ours.name
        return text[:m.start(1)] + body + text[m.end(1):]
    line = {
        "hyprland": 'require("%s")' % ours.stem if ours.suffix == ".lua" else "source = %s" % ours,
        "niri": 'include "%s"' % ours.name,
        "sway": "include %s" % ours,
        "mango": "source=./%s" % ours.name,
    }[comp]
    return text.rstrip("\n") + "\n" + line + "\n"


def run(argv):
    if not shutil.which(argv[0]):
        return None
    return subprocess.run(argv, capture_output=True, text=True, timeout=10)


def verify(comp, main, state):
    """Returns an error message, or None when the compositor accepts the config."""
    if comp == "hyprland":
        run(["hyprctl", "reload"])
        r = run(["hyprctl", "configerrors"])
        text = (r.stdout.strip() if r and r.returncode == 0 else "")
        return text if NAME.replace("-", "_") in text else None
    check = {
        "niri": ["niri", "validate", "-c", str(main)],
        "sway": ["sway", "-C", "-c", str(main)],
        "mango": ["mango", "-c", str(main), "-p"],
        "umbriel": ["umbriel", "config", "validate", "-c", str(main)],
    }.get(comp)
    if check:
        r = run(check)
        if r and r.returncode:
            return (r.stderr or r.stdout).strip()[-300:]
    if comp == "sway":
        run(["swaymsg", "reload"])
        for k, axis in (("gaps_in", "inner"), ("gaps_out", "outer")):
            if k in state:
                run(["swaymsg", "gaps %s all set %d" % (axis, state[k])])
    if comp == "mango":
        r = run(["mmsg", "dispatch", "reload_config"])
        if r and r.returncode:
            run(["mmsg", "-d", "reload_config"])
    return None


def put(path, text):
    """Atomic write that keeps a symlinked config a symlink."""
    real = path.resolve()
    tmp = real.with_name(real.name + ".tmp")
    tmp.write_text(text)
    if real.exists():
        shutil.copymode(real, tmp)
    os.replace(tmp, real)


def supported_for(comp, hypr_desc=None):
    if comp == "hyprland" and hypr_desc:
        return [k for k, opt in HYPR.items() if opt in hypr_desc]
    return list(SUPPORTED[comp])


def umbriel_main_conflicts(main, state):
    """Umbriel applies config.toml after its includes, so keys defined directly in config.toml override our file."""
    import tomllib
    try:
        direct = tomllib.loads(read(main) or "")
    except Exception:
        return []
    conflicts = []
    for k in state:
        if k == "__monitors":
            direct_out = direct.get("output")
            if isinstance(direct_out, dict):
                for name in state[k]:
                    if name in direct_out:
                        conflicts.append("output." + name)
            continue
        if k == "__binds":
            direct_kb = direct.get("keybinds")
            if isinstance(direct_kb, dict):
                mod_map = {"SUPER": "Mod", "CTRL": "Ctrl", "ALT": "Alt", "SHIFT": "Shift"}
                for b in state[k]:
                    combo = "+".join([mod_map[m] for m in b["mods"]] + [b["key"]])
                    if combo in direct_kb:
                        conflicts.append("keybinds." + combo)
            continue
        dotted = UMBRIEL.get(k)
        if not dotted:
            continue
        node = direct
        for part in dotted.split("."):
            node = node.get(part) if isinstance(node, dict) else None
        if node is not None:
            conflicts.append(dotted)
    return conflicts


def monitor_conflicts(comp, main, ours, monitors):
    """Niri and MangoWC use the first matching monitor block/rule, so an earlier entry in user config overrides our include."""
    if not monitors:
        return []
    conflicts = []
    if comp == "niri":
        text = re.sub(r"/\*.*?\*/", "", niri_text(main, ours), flags=re.S)
        for name in monitors:
            if (re.search(r'(?<![\w-])output\s+"' + re.escape(name) + r'"\s*\{', text) or
                    re.search(r"(?m)^\s*output\s+" + re.escape(name) + r"\s*\{", text)):
                conflicts.append(name)
    elif comp == "mango":
        text = gather(main, r"\s*source(?:-optional)?\s*=\s*(.+)", ours)
        rules = []
        for raw_line in text.splitlines():
            line = re.sub(r"#.*$", "", raw_line).strip()
            m = re.match(r"^monitor_rule\s*=\s*(.+)$", line)
            if m:
                rules.append(m.group(1).strip())
        for name in monitors:
            for rhs in rules:
                nm = re.search(r"(?:^|,)\s*name\s*:\s*([^,\s]+)", rhs)
                pat = nm.group(1).strip() if nm else rhs.split(",")[0].strip()
                if not pat:
                    continue
                if pat == name:
                    conflicts.append(name)
                    break
                try:
                    if re.fullmatch(pat, name):
                        conflicts.append(name)
                        break
                except re.error:
                    pass
    return conflicts


def restore_live_monitors(comp, live_restore):
    """Best-effort live fallback when reverting a monitor that had no prior rule in user config."""
    if not live_restore:
        return
    tr_names = {
        0: "normal", 1: "90", 2: "180", 3: "270",
        4: "flipped", 5: "flipped-90", 6: "flipped-180", 7: "flipped-270",
    }
    for name, raw in live_restore.items():
        try:
            m = clean_monitor_entry(name, raw)
        except Exception:
            continue
        r = round(float(m["refresh"]), 3)
        hz_s = str(int(round(r))) if abs(r - round(r)) < 0.0005 else ("%.3f" % r).rstrip("0").rstrip(".")
        if comp == "hyprland":
            pos = "%dx%d" % (m["x"], m["y"]) if ("x" in m and "y" in m) else "auto"
            val = "%s,%dx%d@%s,%s,%s,transform,%d" % (name, m["width"], m["height"], hz_s, pos, m["scale"], m["transform"])
            run(["hyprctl", "keyword", "monitor", val])
        elif comp == "sway":
            args = ["swaymsg", "output", name, "mode", "%dx%d@%sHz" % (m["width"], m["height"], hz_s),
                    "scale", str(m["scale"]), "transform", tr_names[m["transform"]]]
            if "x" in m and "y" in m:
                args += ["pos", str(m["x"]), str(m["y"])]
            run(args)
        elif comp == "niri":
            run(["niri", "msg", "output", name, "mode", "%dx%d@%.3f" % (m["width"], m["height"], m["refresh"])])
            run(["niri", "msg", "output", name, "scale", str(m["scale"])])
            run(["niri", "msg", "output", name, "transform", tr_names[m["transform"]]])
        elif shutil.which("wlr-randr"):
            args = ["wlr-randr", "--output", name, "--mode", "%dx%d@%sHz" % (m["width"], m["height"], hz_s),
                    "--scale", str(m["scale"]), "--transform", tr_names[m["transform"]]]
            if "x" in m and "y" in m:
                args += ["--pos", "%d,%d" % (m["x"], m["y"])]
            run(args)


def apply(comp, changes, hypr_desc=None):
    main, ours = paths(comp)
    if not main.exists():
        raise RuntimeError("config not found: %s" % main)
    allowed = set(supported_for(comp, hypr_desc))
    state_file = ours.parent / (NAME + "-state.json")
    state = json.loads(read(state_file) or "{}")
    live_restore = {}
    for key, value in changes.items():
        if key == "*":
            state = {}
        elif key == "__revert_live":
            if isinstance(value, dict):
                live_restore = value
        elif key == "__binds":
            cleaned = clean_binds(comp, value)
            if cleaned:
                state["__binds"] = cleaned
            else:
                state.pop("__binds", None)
        elif key == "__monitors":
            if value is None:
                state.pop("__monitors", None)
            elif isinstance(value, dict):
                cur_m = dict(state.get("__monitors") or {})
                for mname, mval in value.items():
                    if mval is None:
                        cur_m.pop(mname, None)
                    else:
                        cur_m[mname] = clean_monitor_entry(mname, mval)
                if cur_m:
                    state["__monitors"] = cur_m
                else:
                    state.pop("__monitors", None)
            else:
                raise ValueError("monitors must be a dict")
        elif key not in allowed:
            raise ValueError("not supported here: " + key)
        elif value is None:
            state.pop(key, None)
        else:
            state[key] = clean(key, value)
    if comp == "umbriel":
        conflicts = umbriel_main_conflicts(main, state)
        if conflicts:
            raise RuntimeError(
                "Umbriel applies %s after includes; remove or edit directly there: %s"
                % (main.name, ", ".join(conflicts))
            )
    if comp in ("niri", "mango") and state.get("__monitors"):
        m_conflicts = monitor_conflicts(comp, main, ours, state["__monitors"])
        if m_conflicts:
            kind = "output block" if comp == "niri" else "monitor_rule"
            raise RuntimeError(
                "%s uses the first matching %s; remove or comment out existing %s for: %s"
                % (comp, kind, kind, ", ".join(m_conflicts))
            )
    old = {p: (p.read_text() if p.exists() else None) for p in (main, ours, state_file)}
    backup = main.with_name(main.name + ".before-compositor-plugin")
    try:
        if not backup.exists():
            shutil.copy2(main, backup)
        put(ours, render(comp, state, main, ours))
        linked = with_include(comp, old[main], ours)
        if linked != old[main]:
            put(main, linked)
        put(state_file, json.dumps(state, ensure_ascii=False))
        error = verify(comp, main, state)
        if error:
            raise RuntimeError(error)
        if live_restore:
            restore_live_monitors(comp, live_restore)
    except Exception:
        for p, text in old.items():
            if text is None:
                p.unlink(missing_ok=True)
            elif read(p) != text:
                put(p, text)
        verify(comp, main, {})
        raise


def main(argv):
    command, comp = argv[0], argv[1]
    try:
        if comp not in SUPPORTED:
            raise RuntimeError("unsupported compositor: " + comp)
        conf, ours = paths(comp)
        if command == "get" and not conf.exists():
            print(json.dumps({
                "supported": [],
                "values": {},
                "base_values": {},
                "changed": [],
                "binds": [],
                "bind_actions": [],
                "can_unbind": comp in ("hyprland", "sway"),
                "can_replace_bind": comp != "mango",
                "existing_binds": [],
                "monitors": [],
                "saved_monitors": {},
                "error": "config not found: %s" % conf,
                "file": str(ours),
            }))
            return
        hypr_desc = hypr_descriptions() if comp == "hyprland" else None
        error = None
        if command == "set":
            try:
                apply(comp, json.loads(argv[2]), hypr_desc=hypr_desc)
                if comp == "hyprland":
                    hypr_desc = hypr_descriptions()
            except Exception as e:
                error = str(e)
        state = json.loads(read(ours.parent / (NAME + "-state.json")) or "{}")
        saved_binds = state.get("__binds", [])
        saved_monitors = state.get("__monitors", {})
        opt_state = {k: v for k, v in state.items() if k not in ("__binds", "__monitors")}
        base_values = current(comp, conf, ours, hypr_desc=hypr_desc)
        values = dict(base_values)
        values.update(opt_state)
        print(json.dumps({
            "supported": supported_for(comp, hypr_desc),
            "values": values,
            "base_values": base_values,
            "changed": sorted(opt_state),
            "binds": saved_binds,
            "bind_actions": BIND_ACTIONS[comp],
            "can_unbind": comp in ("hyprland", "sway"),
            "can_replace_bind": comp != "mango",
            "existing_binds": existing_binds(comp, conf, ours),
            "monitors": detect_monitors(comp),
            "saved_monitors": saved_monitors,
            "error": error,
            "file": str(ours),
        }, ensure_ascii=False))
    except Exception as e:
        print(json.dumps({"error": str(e), "supported": [], "values": {}, "base_values": {}, "changed": [], "binds": [], "bind_actions": [], "existing_binds": [], "monitors": [], "saved_monitors": {}}, ensure_ascii=False))


if __name__ == "__main__":
    main(sys.argv[1:])
