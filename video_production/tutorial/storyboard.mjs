// لقطات كل مشهد من الالتقاط الحقيقي للتطبيق (أسماؤها في out/manifest_ch*.json).
// beat: اسم لقطة أو سلسلة إطارات، أو كائن:
//   n       الاسم
//   w       وزن مدة اللقطة الثابتة (الافتراضي 1)
//   speed   سرعة تشغيل سلسلة الإطارات (الافتراضي 1، والتمرير 0.85)
//   last    استخدام آخر إطار من سلسلة كلقطة ثابتة
//   first   استخدام أول إطار من سلسلة كلقطة ثابتة
//   xfade   تلاشٍ متقاطع من اللقطة السابقة (ث)
//   xin     يبدأ المشهد بتلاشٍ من آخر صورة في المشهد السابق
//   zoom    [x, y, s] تقريب الكاميرا من الهاتف نحو النقطة y (منطقياً 390×844)
//   crop    [x, y, s] قص داخل الشاشة لهذه اللقطة فقط
//   hl      مستطيل الإبراز: اسم من markRect أو [x, y, w, h] منطقياً
//   light   شريط الحالة بالوضع الفاتح
//   notap   تجاهل نقطة اللمس المسجّلة لهذه اللقطة

export const BEATS = {
  S02: { beats: [{ n: 'c1_splash', speed: 0.8 }, 'c1_home_enter', { n: 'c1_home_empty', w: 3, hl: 'hero' }] },

  S03: { beats: [{ n: 'c1_home_empty', w: 0.6 }, 'c1_to_device', { n: 'c1_device', w: 0.8 }, 'c1_scanning', { n: 'c1_found', w: 1.6, hl: 'freematics' },
    'c1_connecting', { n: 'c1_connected', w: 0.6 }, 'c1_scroll_top', { n: 'c1_connected_top', w: 1.4, zoom: [195, 250, 1.25] }] },
  S04: { beats: ['c1_scroll_back', 'c1_scroll_detect', { n: 'c1_detect_run2', w: 1 }, { n: 'c1_detect_run4', w: 1, xfade: 0.4 },
    { n: 'c1_detect_run6', w: 1, xfade: 0.4 }, { n: 'c1_detect_ok', w: 2.6, xfade: 0.4, hl: 'protocol', zoom: [195, 330, 1.25] }] },
  S05: { beats: ['c1_scroll_dropdown', { n: 'c1_dropdown', w: 0.5 }, 'c1_menu_open', { n: 'c1_menu', w: 1.2 }, { n: 'c1_tools', w: 1.2, xfade: 0.4 },
    'c1_scroll_fw', { n: 'c1_firmware', w: 0.7 }, 'c1_scroll_stat', { n: 'c1_stat', w: 0.7 }, { n: 'c1_log', w: 0.8, xfade: 0.4 }] },

  S06: { beats: [{ n: 'c2_home_connected', w: 1, xin: true }, 'c2_sheet_open', { n: 'c2_sheet', w: 1 }, 'c2_form_open', { n: 'c2_form', w: 1.2 }] },
  S07: { beats: [{ n: 'c2_form', w: 0.6 }, 'c2_vin_read', { n: 'c2_vin', w: 1.4, zoom: [195, 180, 1.25] }, 'c2_type_name', { n: 'c2_name', w: 1 }] },
  S08: { beats: [{ n: 'c2_name', w: 0.5 }, 'c2_make_open', { n: 'c2_make_sheet', w: 0.4 }, { n: 'c2_make_search', w: 0.8 }, 'c2_make_close',
    'c2_model_open', { n: 'c2_model_sheet', w: 0.3 }, { n: 'c2_model_search', w: 0.6 }, 'c2_model_close',
    'c2_year_open', { n: 'c2_year_sheet', w: 0.3 }, { n: 'c2_year_search', w: 0.6 }, 'c2_year_close'] },
  S09: { beats: [{ n: 'c2_year_close', last: true, w: 0.4 }, 'c2_odo_read', { n: 'c2_odometer', w: 1, zoom: [195, 560, 1.2] }, 'c2_saving',
    { n: 'c2_saved', w: 1.6, hl: 'result_tile' }, 'c2_selected', { n: 'c2_home_vehicle', w: 1 }] },
  S10: { beats: [{ n: 'c2_home_vehicle', w: 0.6 }, 'c2_img_sheet_open', { n: 'c2_img_sheet', w: 1.4 }, 'c2_crop_open', { n: 'c2_crop', w: 1.8 }] },
  S11: { beats: [{ n: 'c2_crop', w: 0.5 }, { n: 'c2_crop_preview', w: 1.8, xfade: 0.5 }, 'c2_img_back', 'c2_scroll_top', { n: 'c2_home_image', w: 1.8 }] },

  S12: { beats: [{ n: 'c2_scroll_overview', first: true, w: 3, xfade: 0.6, zoom: [195, 470, 1.16], hl: 'vehicle_specs' }] },
  S13: { beats: ['c2_scroll_overview', { n: 'c2_overview', w: 1.4 }, 'c2_scroll_tools', { n: 'c2_tools', w: 1 }, 'c2_scroll_more', 'c2_more_open',
    'c2_more_scroll', { n: 'c2_more', w: 1.4, hl: 'navbar' }] },

  S14: { beats: [{ n: 'c3_home', w: 1, xin: true }, 'c3_to_scanner', { n: 'c3_scanner', w: 2, hl: 'start_scan' }] },
  S15: { beats: [{ n: 'c3_scan', zoom: [195, 470, 1.2] }] },
  S16: { beats: [{ n: 'c3_result', w: 0.8 }, { n: 'c3_banner', w: 2.2, zoom: [195, 140, 1.3] }, 'c3_ack', 'c3_swipe_snack', { n: 'c3_result_clean', w: 1 }] },
  S17: { beats: ['c3_res_scroll_0', { n: 'c3_sec_0', w: 1.2 }, { n: 'c3_sec_2', w: 1, xfade: 0.5 }, { n: 'c3_sec_4', w: 1, xfade: 0.5 }, { n: 'c3_sec_6', w: 1, xfade: 0.5 }] },
  S18: { beats: [{ n: 'c3_actions', w: 1, xin: true }, 'c3_scroll_clear', { n: 'c3_clear_btn', w: 0.5 }, 'c3_clear_dlg1_open', { n: 'c3_clear_dlg1', w: 1.2 },
    'c3_clear_dlg2_open', { n: 'c3_clear_dlg2', w: 0.7 }, 'c3_clear_check', { n: 'c3_clear_checked', w: 1.3, hl: 'clear_check' }, 'c3_clear_cancel'] },
  S19: { beats: [{ n: 'c3_clear_cancel', last: true, w: 0.4 }, 'c3_to_systems', { n: 'c3_systems', w: 1.4 }, 'c3_systems_scroll', { n: 'c3_systems2', w: 1.2 }] },

  S20: { beats: ['c3_back_systems', 'c3_back_home', { n: 'c3_home_banner', w: 0.7 }, 'c3_to_faults', { n: 'c3_faults', w: 1.6 }, 'c3_faults_scroll', { n: 'c3_faults2', w: 1 }] },
  S21: { beats: ['c3_faults_up', 'c3_to_details', { n: 'c3_details', w: 1.4 }, 'c3_details_scroll', { n: 'c3_details2', w: 1 }, 'c3_details_scroll2', { n: 'c3_details3', w: 1 }] },

  S22: { beats: [{ n: 'c4_scroll_tools', last: true, w: 0.8, xin: true }, 'c4_to_live', { n: 'c4_live_wait', w: 0.4 }, 'c4_live_fill', 'c4_rev_up', 'c4_rev_up2'] },
  S23: { beats: ['c4_scroll_all', { n: 'c4_all', w: 1 }, 'c4_scroll_all2', { n: 'c4_all2', w: 0.6 }, 'c4_scroll_chips', 'c4_chip', { n: 'c4_chip_temp', w: 1.8, hl: 'coolant_tile' }] },
  S24: { beats: [{ n: 'c4_live_top', xin: true }, { n: 'c4_heat', speed: 2 }, { n: 'c4_heat_alert', w: 1.2 }, { n: 'c4_crit', speed: 2 }, { n: 'c4_critical', w: 1.6, zoom: [195, 250, 1.25] }] },
  S25: { beats: ['c4_ack_heat', 'c4_scroll_coolant', 'c4_anom_open', { n: 'c4_anom', w: 3, zoom: [195, 560, 1.22] }] },
  S26: { beats: [{ n: 'c4_rec_ready', w: 0.8, xin: true }, 'c4_rec_start', { n: 'c4_recording', w: 0.6 }, 'c4_scroll_rec', { n: 'c4_rec_bar', w: 0.6 }, 'c4_rec_saved', { n: 'c4_rec_card', w: 1.4 }] },

  S27: { beats: [{ n: 'c4_home_alerts', w: 0.8, xin: true }, 'c4_to_notifs', { n: 'c4_notifs', w: 0.8 }, 'c4_sev_open', { n: 'c4_sev_menu', w: 0.8 }, 'c4_sev_pick',
    { n: 'c4_notifs_critical', w: 1 }, 'c4_filter_clear', 'c4_notifs_down', 'c4_swipe_del', 'c4_swipe_del_end', { n: 'c4_notif_deleted', w: 1.2 }] },
  S28: { beats: [{ n: 'c4_notif_deleted', w: 0.3 }, 'c4_prefs_open', { n: 'c4_prefs', w: 1.6 }, 'c4_to_monitoring', { n: 'c4_monitoring', w: 1.6 }, 'c4_mon_scroll', { n: 'c4_monitoring2', w: 1.2 }] },
  S29: { beats: [{ n: 'c4_monitoring2', w: 0.3 }, 'c4_mon_scroll2', 'c4_scroll_limits', { n: 'c4_limits', w: 0.8 }, 'c4_limit_plus_0', 'c4_limit_plus_1',
    { n: 'c4_limits_changed', w: 1, hl: 'limit_row' }, 'c4_limits_saving', { n: 'c4_limits_saved', w: 1.4 }] },

  S30: { beats: [{ n: 'c7_back_baseline', last: true, w: 0.6, xin: true }, 'c7_to_health', 'c7_health_anim', { n: 'c7_health', w: 1.4 },
    { n: 'c7_health2', w: 1.1, xfade: 0.5 }, { n: 'c7_health8', w: 1.1, xfade: 0.5 }, { n: 'c7_health11', w: 1.1, xfade: 0.5 }] },
  S31: { beats: [{ n: 'c5_to_history', xin: true }, { n: 'c5_history', w: 0.6 }, 'c5_search_type', { n: 'c5_search', w: 0.7 }, 'c5_hist_sheet_open',
    { n: 'c5_hist_sheet', w: 1.1 }, { n: 'c5_health_record', w: 1.2, xfade: 0.6 }] },

  S32: { beats: [{ n: 'c5_ai_sessions', w: 0.9, xin: true }, 'c5_select_0', 'c5_select_1', { n: 'c5_selected', w: 0.9 },
    { n: 'c5_table', w: 0.9, xfade: 0.5 }, { n: 'c5_preview', w: 1.2, xfade: 0.5 }, 'c5_sending'] },
  S33: { beats: [{ n: 'c5_result', w: 1.2 }, 'c5_result_scroll_0', { n: 'c5_result2', w: 1 }, 'c5_result_scroll_1', { n: 'c5_result3', w: 1 }, 'c5_result_scroll_2', { n: 'c5_result4', w: 1 }] },

  S34: { beats: [{ n: 'c6_scroll_tools', last: true, w: 0.6, xin: true }, 'c6_to_assistant', { n: 'c6_assistant_home', w: 1.2 }, 'c6_home_scroll',
    { n: 'c6_assistant_home2', w: 0.9 }, 'c6_home_up', 'c6_to_chat', { n: 'c6_chat_empty', w: 0.5 }, 'c6_type', { n: 'c6_typed', w: 0.6 }] },
  S35: { beats: ['c6_thinking', { n: 'c6_stream', speed: 1.6 }, { n: 'c6_answer', w: 0.9 }, { n: 'c6_answer3', w: 0.9, xfade: 0.5 }, { n: 'c6_answer6', w: 1, xfade: 0.5 },
    'c6_to_maintenance', { n: 'c6_maintenance', w: 1 }] },

  S36: { beats: [{ n: 'c7_scroll_tools', last: true, w: 0.5, xin: true }, 'c7_to_maint', { n: 'c7_maint', w: 1 }, 'c7_scroll_log', { n: 'c7_due', w: 1, hl: 'due_row' },
    'c7_log_open', { n: 'c7_log_dialog', w: 1.3 }, 'c7_log_saving', { n: 'c7_logged', w: 1.5 }] },
  S37: { beats: [{ n: 'c7_baseline', w: 1.4, xin: true }, 'c7_base_scroll_0', { n: 'c7_baseline2', w: 1 }, 'c7_base_scroll_1', { n: 'c7_baseline3', w: 1 }] },

  S38: { beats: [{ n: 'c8_scroll_tools', last: true, w: 0.5, xin: true }, 'c8_to_reports', { n: 'c8_reports', w: 1 }, 'c8_reports_scroll', { n: 'c8_reports2', w: 0.8 },
    'c8_reports_up', 'c8_options_open', { n: 'c8_options', w: 0.7 }, 'c8_mask_toggle', { n: 'c8_options_masked', w: 1.2, hl: 'mask_switch' }] },
  S39: { beats: ['c8_generating', { n: 'c8_preview', w: 1.2 }, 'c8_preview_scroll_0', { n: 'c8_preview2', w: 0.8 }, 'c8_preview_scroll_1', { n: 'c8_preview3', w: 0.8 }, { n: 'c8_shared', w: 1 }] },

  S40: { beats: [{ n: 'c8_trips', w: 0.9, xin: true }, 'c8_trips_scroll', { n: 'c8_trips2', w: 0.5 }, 'c8_trip_open', { n: 'c8_trip_details', w: 1 },
    { n: 'c8_sync', w: 0.8, xfade: 0.6 }, 'c8_syncing', { n: 'c8_sync_done', w: 1.2 }] },
  S41: { beats: [{ n: 'c8_settings', w: 0.8, xin: true }, 'c8_theme_light', { n: 'c8_settings_light', w: 0.7, light: true }, { n: 'c8_home_light_enter', light: true },
    { n: 'c8_home_light', w: 1.2, light: true }, { n: 'c8_back_settings', light: true }, 'c8_theme_dark', { n: 'c8_settings_motion', w: 0.9 },
    { n: 'c8_advanced', w: 0.9, xfade: 0.5 }, { n: 'c8_version', w: 0.6, xfade: 0.5 }] },

  // ثلاثة هواتف: فارغة • خطأ • نجاح
  S42: { trio: [['c3_scanner_empty', 'فارغة'], ['c9_scanner_disconnected', 'خطأ'], ['c2_home_image', 'نجاح']] },
  // الخاتمة: ثلاثة هواتف ثم الشعار
  S43: { trio: [['c4_rev', null], ['c6_answer', null], ['c7_health', null]], trioUntil: 7.0 },
};

// الافتتاح والختام
export const BRAND = {
  S01: { lines: [{ text: 'مركز تشخيص سيارتك في جيبك', big: true }, { text: 'يقرأ الأعطال، ويراقب الحساسات، ويشرح لك حالة سيارتك بالعربية.' }],
    starts: [0.4, 1.5, 3.0, 4.6] },
  S43: { from: 7.0, lines: [{ text: 'قريباً على App Store و Google Play', big: true }], starts: [0.2, 0.9, 2.0] },
};
