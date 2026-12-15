// لقطات كل مشهد في الإصدار الثاني (أسماؤها في out_v2/manifest_ch*.json).
// صيغة الإيقاعات (beats) كما في storyboard.mjs للإصدار الأول.

export const BEATS = {
  V02: { beats: [{ n: 'c1_splash', speed: 0.8 }, 'c1_home_enter', { n: 'c1_home_empty', w: 3, hl: 'hero' }] },

  V03: { beats: [{ n: 'c1_home_empty', w: 0.6, hl: 'manage_btn' }, 'c1_to_device', { n: 'c1_device', w: 0.8 }, 'c1_scanning', { n: 'c1_found', w: 1.6, hl: 'freematics' },
    'c1_connecting', { n: 'c1_connected', w: 0.5 }, 'c1_scroll_top', { n: 'c1_connected_top', w: 1.3, zoom: [195, 250, 1.25] }] },
  V04: { beats: ['c1_scroll_back', 'c1_scroll_detect', { n: 'c1_detect_run2', w: 0.7 }, { n: 'c1_detect_run4', w: 0.7, xfade: 0.4 },
    { n: 'c1_detect_ok', w: 1.6, xfade: 0.4, hl: 'protocol' }, 'c1_scroll_dropdown', 'c1_menu_open', { n: 'c1_menu', w: 0.8 },
    { n: 'c1_tools', w: 1.1, xfade: 0.4, hl: 'retry_btn' }, { n: 'c1_firmware', w: 0.6, xfade: 0.4 }, { n: 'c1_stats', w: 0.5, xfade: 0.4 }, { n: 'c1_log', w: 0.6, xfade: 0.4 }] },

  V05: { beats: [{ n: 'c2_home_disc', w: 0.6, xin: true }, 'c2_collapse', { n: 'c2_home_connected', w: 1.2, hl: 'badge' }, 'c2_sheet_open',
    { n: 'c2_sheet', w: 1.1, hl: 'add_vehicle' }, 'c2_form_open', { n: 'c2_form', w: 0.7 }] },
  V06: { beats: [{ n: 'c2_form', w: 0.3 }, 'c2_to_vin', { n: 'c2_vin_step', w: 0.5 }, 'c2_vin_read', { n: 'c2_vin', w: 0.8 }, 'c2_scroll_decode',
    { n: 'c2_decode', w: 1.8, hl: 'decode_card' }, 'c2_apply', { n: 'c2_applied', w: 0.9 }] },
  V07: { beats: ['c2_form_up', { n: 'c2_form_filled', w: 0.8 }, 'c2_model_open', { n: 'c2_model_sheet', w: 0.3 }, 'c2_model_type', { n: 'c2_model_search', w: 0.5 },
    'c2_model_close', { n: 'c2_identity', w: 0.5 }, 'c2_scroll_name', 'c2_type_name', { n: 'c2_name', w: 0.4 }, 'c2_odo_read', { n: 'c2_odometer', w: 1.3, hl: 'odo_field' }] },
  V08: { beats: [{ n: 'c2_before_save', w: 0.4 }, 'c2_saving', { n: 'c2_saved', w: 1.1, hl: 'result_tile' }, 'c2_selected', { n: 'c2_home_vehicle', w: 0.6 },
    'c2_scroll_card', { n: 'c2_card', w: 2.4, zoom: [195, 560, 1.18], hl: 'card_vin' }] },

  V09: { beats: ['c2_card_top', 'c2_img_sheet_open', { n: 'c2_img_sheet', w: 0.9 }, 'c2_crop_open', { n: 'c2_crop', w: 1.2 }, { n: 'c2_crop_preview', w: 1, xfade: 0.5 },
    'c2_img_back', 'c2_scroll_top', { n: 'c2_home_image', w: 1.2 }] },
  V10: { beats: ['c2_scroll_specs', { n: 'c2_specs_row', w: 0.6 }, 'c2_specs_open', { n: 'c2_specs_sheet', w: 0.9 }, { n: 'c2_specs_filled', w: 0.7, xfade: 0.4 },
    { n: 'c2_specs_ready', w: 1.1, xfade: 0.4, hl: 'specs_save' }, 'c2_specs_saving', { n: 'c2_specs_saved', w: 1.2 }] },

  V11: { beats: [{ n: 'c5_scroll_carousel', xin: true }, { n: 'c5_car_fav', w: 1.2, hl: 'car_dots' }, 'c5_swipe1', { n: 'c5_car_health', w: 1.3 }, 'c5_swipe2', { n: 'c5_car_maint', w: 1.3 }] },
  V12: { beats: [{ n: 'c2_scroll_tools', xin: true }, { n: 'c2_tools', w: 1.1, hl: 'view_more' }, 'c2_to_tools_tab', { n: 'c2_tools_tab', w: 1.3, hl: 'tools_grid' },
    { n: 'c2_tools_tab', w: 1.4, hl: 'navbar', zoom: [195, 790, 1.3] }] },

  V13: { beats: [{ n: 'c3_home', w: 0.6, xin: true }, 'c3_to_scanner', { n: 'c3_scanner', w: 1.1, hl: 'start_scan' }, { n: 'c3_scan', zoom: [195, 470, 1.2] }] },
  V14: { beats: [{ n: 'c3_result', w: 0.6 }, { n: 'c3_banner', w: 1.8, zoom: [195, 140, 1.3] }, 'c3_ack', 'c3_swipe_snack', { n: 'c3_result_clean', w: 0.8 }] },
  V15: { beats: ['c3_res_scroll_0', { n: 'c3_sec_0', w: 1 }, { n: 'c3_sec_2', w: 0.9, xfade: 0.5 }, { n: 'c3_sec_4', w: 0.9, xfade: 0.5 }, { n: 'c3_sec_6', w: 0.9, xfade: 0.5 }] },
  V16: { beats: [{ n: 'c3_actions', w: 0.6, xin: true }, 'c3_scroll_clear', { n: 'c3_clear_btn', w: 0.4 }, 'c3_clear_dlg1_open', { n: 'c3_clear_dlg1', w: 1 },
    'c3_clear_dlg2_open', { n: 'c3_clear_dlg2', w: 0.5 }, 'c3_clear_check', { n: 'c3_clear_checked', w: 1.2, hl: 'clear_check' }, 'c3_clear_cancel'] },
  V17: { beats: ['c3_back_scanner', 'c3_to_systems_tab', 'c3_to_systems', { n: 'c3_systems', w: 1.5, hl: 'srs_row' }, 'c3_systems_scroll', { n: 'c3_systems2', w: 1 }] },

  V18: { beats: ['c3_back_systems', 'c3_to_faults', { n: 'c3_faults_pending', w: 1.2, hl: 'pending_card' }, 'c3_faults_load', { n: 'c3_faults', w: 1.5, hl: 'fault_cause' }, 'c3_faults_scroll', { n: 'c3_faults2', w: 0.7 }] },
  V19: { beats: ['c3_faults_up', 'c3_to_details', { n: 'c3_details', w: 1 }, 'c3_details_scroll_0', { n: 'c3_details2', w: 0.7 }, 'c3_details_scroll_1', { n: 'c3_details3', w: 0.7 },
    { n: 'c3_faults', w: 1.4, xfade: 0.6, hl: 'related_card' }] },

  V20: { beats: [{ n: 'c4_to_live_tab', xin: true }, 'c4_to_live', { n: 'c4_live_wait', w: 0.3 }, { n: 'c4_live_fill', speed: 2 }, { n: 'c4_rev_up', speed: 1.5 }, { n: 'c4_rev_up2', speed: 1.5 },
    'c4_scroll_chips', { n: 'c4_all', w: 0.5 }, 'c4_chip', { n: 'c4_chip_temp', w: 1.4, hl: 'coolant_tile' }] },
  V21: { beats: [{ n: 'c4_live_top', xin: true }, { n: 'c4_heat', speed: 2 }, { n: 'c4_heat_alert', w: 1.2 }, { n: 'c4_crit', speed: 2 }, { n: 'c4_critical', w: 1.6, zoom: [195, 250, 1.25] }] },
  V22: { beats: ['c4_ack_heat', 'c4_scroll_coolant', 'c4_anom_open', { n: 'c4_anom', w: 3, zoom: [195, 560, 1.22] }] },
  V23: { beats: [{ n: 'c4_rec_ready', w: 0.6, xin: true }, 'c4_rec_start', { n: 'c4_recording', w: 0.4 }, 'c4_scroll_rec', { n: 'c4_rec_bar', w: 0.4 }, 'c4_rec_saved', { n: 'c4_rec_card', w: 1.2 }] },

  V24: { beats: [{ n: 'c4_home_alerts', w: 0.6, xin: true }, 'c4_to_notifs', { n: 'c4_notifs', w: 0.7 }, 'c4_sev_open', { n: 'c4_sev_menu', w: 0.6 }, 'c4_sev_pick',
    { n: 'c4_notifs_critical', w: 1.1, hl: 'filter_bar' }, 'c4_filter_clear', 'c4_notifs_down', 'c4_swipe_del', 'c4_swipe_del_end', { n: 'c4_notif_deleted', w: 1 }] },
  V25: { beats: ['c4_prefs_open', { n: 'c4_prefs', w: 1 }, 'c4_to_monitoring', { n: 'c4_monitoring', w: 1.2 }, 'c4_mon_scroll', { n: 'c4_monitoring2', w: 0.5 }, 'c4_scroll_limits',
    { n: 'c4_limits', w: 0.4 }, 'c4_limit_plus_0', 'c4_limit_plus_1', { n: 'c4_limits_changed', w: 1.1, hl: 'limit_row' }, 'c4_limits_saving', { n: 'c4_limits_saved', w: 1 }] },

  V26: { beats: [{ n: 'c8_scroll_trips_tool', xin: true }, 'c8_to_trips', { n: 'c8_trips', w: 1.2, hl: 'trips_total' }, { n: 'c8_trip_list', w: 0.6, xfade: 0.5 }, 'c8_trip_menu', 'c8_trip_open',
    { n: 'c8_trip_details', w: 1.3, hl: 'odo_added' }, 'c8_trip_scroll_0', { n: 'c8_trip_details2', w: 1.4, hl: 'consumption' }] },
  V27: { beats: [{ n: 'c8_route_card', w: 0.6, xin: true }, 'c8_consent_open', { n: 'c8_consent', w: 1.2, hl: 'consent_btn' }, 'c8_consent_ok', { n: 'c8_route_on', w: 0.4 },
    { n: 'c8_view_route', w: 0.6, xfade: 0.5 }, 'c8_route_open', { n: 'c8_route', w: 1.3 }, 'c8_route_fit', { n: 'c8_route2', w: 1.4 }] },

  V28: { beats: [{ n: 'c7_to_health', xin: true }, 'c7_health_anim', { n: 'c7_health', w: 1.2 }, { n: 'c7_health2', w: 1, xfade: 0.5 }, { n: 'c7_health5', w: 1, xfade: 0.5 }, { n: 'c7_health8', w: 1, xfade: 0.5 }] },
  V29: { beats: [{ n: 'c5_home', w: 1.1, xin: true, hl: 'history_btn' }, 'c5_to_history', { n: 'c5_history', w: 0.5 }, 'c5_search_type', { n: 'c5_search', w: 0.6 },
    'c5_hist_sheet_open', { n: 'c5_hist_sheet', w: 1 }, { n: 'c5_health_record', w: 1.1, xfade: 0.6 }] },

  V30: { beats: [{ n: 'c5_to_ai_tab', xin: true }, 'c5_to_ai', { n: 'c5_ai_sessions', w: 0.6 }, 'c5_select_0', 'c5_select_1', { n: 'c5_selected', w: 0.7 },
    { n: 'c5_preview', w: 0.8, xfade: 0.5 }, 'c5_sending', { n: 'c5_result', w: 0.9 }, 'c5_result_scroll_0', { n: 'c5_result2', w: 0.7 }, 'c5_result_scroll_1', { n: 'c5_result3', w: 0.7 },
    'c5_result_scroll_2', { n: 'c5_result4', w: 1.2, hl: 'priority1' }] },
  V31: { beats: [{ n: 'c6_home', w: 1.1, xin: true, hl: 'ask_bar' }, 'c6_to_chat', { n: 'c6_chat_empty', w: 0.5 }, { n: 'c6_ai_tab', w: 0.9, xfade: 0.5 }, { n: 'c6_ai_tab2', w: 0.7, xfade: 0.5 },
    { n: 'c6_chat_empty', w: 0.3, xfade: 0.5 }, 'c6_type', { n: 'c6_typed', w: 0.6 }] },
  V32: { beats: ['c6_thinking', { n: 'c6_stream', speed: 1.6 }, { n: 'c6_answer', w: 0.8 }, { n: 'c6_answer3', w: 0.8, xfade: 0.5 }, { n: 'c6_answer5', w: 1.1, xfade: 0.5, hl: 'action_btn' },
    'c6_to_maintenance', { n: 'c6_maintenance', w: 0.9 }] },

  V33: { beats: [{ n: 'c7_scroll_tools', xin: true }, 'c7_to_maint', { n: 'c7_maint', w: 0.8 }, 'c7_scroll_log', { n: 'c7_due', w: 1.1, hl: 'due_row' }, 'c7_log_open', { n: 'c7_log_dialog', w: 1.1 },
    'c7_log_saving', { n: 'c7_logged', w: 1.2 }] },
  V34: { beats: [{ n: 'c7_odo_card', w: 0.6, xin: true }, 'c7_odo_open', { n: 'c7_odo_history', w: 1.8, hl: 'odo_synced' }, { n: 'c9_welcome_card', w: 1.6, xfade: 0.7, hl: 'wb_odometer' }] },
  V35: { beats: [{ n: 'c7_to_baseline_tab', xin: true }, 'c7_to_baseline', { n: 'c7_baseline', w: 1.2 }, 'c7_base_scroll_0', { n: 'c7_baseline2', w: 0.9 }, 'c7_base_scroll_1', { n: 'c7_baseline3', w: 0.9 }] },

  V36: { beats: [{ n: 'c8_to_reports_tab', xin: true }, 'c8_to_reports', { n: 'c8_reports', w: 0.6 }, 'c8_options_open', { n: 'c8_options', w: 0.5 }, 'c8_mask_toggle',
    { n: 'c8_options_masked', w: 1.1, hl: 'mask_switch' }, 'c8_generating', { n: 'c8_preview', w: 1 }, 'c8_preview_scroll_0', { n: 'c8_preview2', w: 0.6 }, { n: 'c8_shared', w: 0.7 }] },
  V37: { beats: [{ n: 'c8_to_sync_tab', xin: true }, 'c8_to_sync', { n: 'c8_sync', w: 1.1, hl: 'sync_now' }, 'c8_syncing', { n: 'c8_sync_done', w: 0.8 }, 'c8_info_open', { n: 'c8_info', w: 1.2 },
    'c8_info_scroll', { n: 'c8_info2', w: 1 }] },
  V38: { beats: [{ n: 'c8_to_settings', xin: true }, { n: 'c8_settings', w: 1.1, hl: 'theme_light' }, 'c8_theme_light', { n: 'c8_settings_light', w: 0.5, light: true },
    { n: 'c8_home_light_enter', light: true }, { n: 'c8_home_light', w: 1, light: true }, { n: 'c8_back_settings', light: true }, 'c8_theme_dark',
    { n: 'c8_settings_motion', w: 1.1, hl: 'reduce_motion' }, { n: 'c8_advanced', w: 0.7, xfade: 0.5 }, { n: 'c8_version', w: 0.5, xfade: 0.5 }] },

  // ثلاثة هواتف: فارغة • خطأ • نجاح
  V39: { trio: [['c9_trips_empty', 'فارغة'], ['c9_connect_failed', 'خطأ'], ['c2_specs_saved', 'نجاح']] },
  // الخاتمة: ثلاثة هواتف ثم الشعار
  V40: { trio: [['c8_home_final', null], ['c6_answer', null], ['c8_route2', null]], trioUntil: 6.0 },
};

// الافتتاح والختام
export const BRAND = {
  V01: { lines: [{ text: 'مركز تشخيص سيارتك في جيبك', big: true }, { text: 'يقرأ الأعطال، ويراقب الحساسات، ويشرح لك حالة سيارتك بالعربية.' }],
    starts: [0.4, 1.5, 3.0, 4.6] },
  V40: { from: 6.0, lines: [{ text: 'قريباً على App Store و Google Play', big: true }], starts: [0.2, 0.9, 2.0] },
};
