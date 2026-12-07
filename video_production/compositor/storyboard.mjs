// الستوريبورد: كل مشهد = سطر تعليق + لقطات حقيقية من التطبيق (بأسمائها في
// out/manifest_*.json) + عنوان قصير + حركة كاميرا ومؤثرات.
// beat: اسم لقطة/سلسلة إطارات، أو {n, w (وزن مدة الثابتة), zoom:[x,y,s], hl:'label'|[x,y,w,h], speed, sfx}
// الإحداثيات بالنقاط المنطقية لشاشة الهاتف (390×844).

const I = { // رموز Material Icons
  car: 0xf6b2, bt: 0xf5c4, btSearch: 0xf5c5, check: 0xf635, warn: 0xf02a0, speed: 0xf01b5, ai: 0xf596, build: 0xf5f3,
  pdf: 0xf0096, health: 0xf7df, bell: 0xf0026, history: 0xf7ef, insights: 0xf820, memory: 0xf8b3, bolt: 0xf5ca,
  thermo: 0xf022c, fuel: 0xf86d, bot: 0xf019a, chart: 0xf0174, timeline: 0xf0236, share: 0xf016a, settings: 0xf0164,
  tune: 0xf0258, route: 0xf0377, sync: 0xf0207, psychology: 0xf00c4, compare: 0xf65d, battery: 0xf5ae,
};

export const FULL = [
  { id: 'open', narr: 'n00', brand: { kind: 'open', sub: 'منصة ذكية لتشخيص المركبات ومراقبة صحتها' }, minDur: 6.5, narrDelay: 2.4,
    sfx: [{ at: 0.1, s: 'rise' }, { at: 1.05, s: 'impact' }] },

  { id: 'intro', narr: 'n01', chapter: '01', kicker: 'Welcome', title: 'مركز تشخيص سيارتك في جيبك', en: 'Your car\'s diagnostic center, in your pocket',
    bullets: [{ icon: I.car, ar: 'واجهة عربية كاملة', en: 'Full Arabic RTL' }, { icon: I.health, ar: 'تشخيص ومراقبة وصيانة', en: 'Diagnose · monitor · maintain' }, { icon: I.ai, ar: 'تحليل ومساعد ذكي', en: 'AI analysis & assistant' }],
    beats: [{ n: 'c1_splash', speed: 0.8 }, { n: 'c1_home_enter' }, { n: 'c1_home_empty', w: 3, zoom: [195, 230, 1.35] }] },

  { id: 'connect', narr: 'n02', chapter: '02', kicker: 'Bluetooth', title: 'اتصال بلمسة واحدة', en: 'Freematics ONE+ Model B over Bluetooth LE',
    bullets: [{ icon: I.btSearch, ar: 'اكتشاف الأجهزة القريبة', en: 'Device discovery' }, { icon: I.check, ar: 'تمييز جهاز Freematics', en: 'Adapter recognized' }, { icon: I.bt, ar: 'إدارة الاتصال', en: 'Connection management' }],
    beats: ['c1_to_device', { n: 'c1_device', w: 1 }, 'c1_scanning', { n: 'c1_found', w: 2, hl: 'freematics' }, { n: 'c1_connecting', sfx: { s: 'connect', at: 1.9 } }, { n: 'c1_connected', w: 0.6 }, 'c1_scroll_top', { n: 'c1_connected_top', w: 1.6, zoom: [195, 250, 1.4] }],
    cards: [{ beat: 'c1_found', dt: 0.6, dur: 3.2, x: 960, y: 760, k: 'BLE • RSSI −56 dBm', v: 'Freematics ONE+ Model B', tone: 'ok' }] },

  { id: 'protocol', narr: 'n03', chapter: '03', kicker: 'Protocol detection', title: 'يكتشف لغة سيارتك تلقائياً', en: 'Automatic vehicle protocol detection',
    bullets: [{ icon: I.tune, ar: 'كشف تلقائي خطوة بخطوة', en: 'Step-by-step auto detection' }, { icon: I.memory, ar: 'التواصل مع وحدة التحكم ECU', en: 'ECU communication' }],
    beats: ['c1_scroll_back', 'c1_scroll_detect', { n: 'c1_detect_run2', w: 1 }, { n: 'c1_detect_run4', w: 1, xfade: 0.25 }, { n: 'c1_detect_run6', w: 1, xfade: 0.25 }, { n: 'c1_detect_ok', w: 3, xfade: 0.3, hl: 'protocol', zoom: [195, 330, 1.35], sfx: { s: 'connect', at: 0.1 } }],
    cards: [{ beat: 'c1_detect_ok', dt: 0.8, dur: 4, x: 960, y: 780, k: 'ISO 15765-4', v: 'CAN 11-bit • 500 kbps', tone: 'ok' }] },

  { id: 'tools', narr: 'n04', chapter: '03', kicker: 'Manual & troubleshooting', title: 'تحكم كامل عند الحاجة', en: 'Manual protocol selection & troubleshooting',
    bullets: [{ icon: I.tune, ar: 'اختيار البروتوكول يدوياً', en: 'Manual protocol' }, { icon: I.sync, ar: 'إعادة المحاولة والكشف الكامل', en: 'Retry & full re-detect' }, { icon: I.memory, ar: 'الفيرموير وحالة الجهاز', en: 'Firmware & device status' }],
    beats: ['c1_scroll_dropdown', { n: 'c1_dropdown', w: 0.7 }, 'c1_menu_open', { n: 'c1_menu', w: 2 }, { n: 'c1_tools', w: 1.6, xfade: 0.3, zoom: [195, 240, 1.3] }, 'c1_scroll_fw', { n: 'c1_firmware', w: 1.3 }, 'c1_scroll_stat', { n: 'c1_stat', w: 1.2 }] },

  { id: 'register', narr: 'n05', chapter: '04', kicker: 'Vehicle registration', title: 'أضف سيارتك في ثوانٍ', en: 'VIN and odometer read from the car',
    bullets: [{ icon: I.memory, ar: 'قراءة رقم الهيكل VIN', en: 'VIN from ECU' }, { icon: I.car, ar: 'الماركة والموديل والسنة', en: 'Make · model · year' }, { icon: I.speed, ar: 'قراءة عداد المسافة', en: 'Odometer (PID A6)' }],
    beats: [{ n: 'c2_home_connected', w: 0.6 }, 'c2_sheet_open', { n: 'c2_sheet', w: 0.6 }, 'c2_form_open', { n: 'c2_form', w: 0.5 }, 'c2_vin_read', { n: 'c2_vin', w: 1.2, zoom: [195, 130, 1.45] }, { n: 'c2_name', w: 0.6 },
      'c2_make_open', { n: 'c2_make_search', w: 0.6 }, 'c2_make_close', 'c2_model_open', { n: 'c2_model_search', w: 0.5 }, 'c2_model_close', 'c2_year_open', { n: 'c2_year_search', w: 0.5 }, 'c2_year_close',
      'c2_odo_read', { n: 'c2_odometer', w: 1.4, zoom: [195, 560, 1.4] }, 'c2_saving', { n: 'c2_saved', w: 0.8 }] },

  { id: 'image', narr: 'n06', chapter: '04', kicker: 'Vehicle card', title: 'سيارتك بصورتها وبياناتها', en: 'Custom image, year, VIN and mileage',
    bullets: [{ icon: I.car, ar: 'صورة مخصصة للمركبة', en: 'Custom vehicle image' }, { icon: I.check, ar: 'سنة الصنع ورقم الهيكل', en: 'Year & VIN' }, { icon: I.speed, ar: 'عداد المسافة ومصدره', en: 'Mileage & source' }],
    beats: ['c2_selected', { n: 'c2_home_vehicle', w: 0.7 }, 'c2_img_sheet_open', { n: 'c2_img_sheet', w: 0.8 }, 'c2_crop_open', { n: 'c2_crop', w: 0.8 }, { n: 'c2_crop_preview', w: 1, xfade: 0.3 }, 'c2_img_back', 'c2_scroll_top', { n: 'c2_home_image', w: 3, zoom: [195, 330, 1.3] }],
    cards: [{ beat: 'c2_home_image', dt: 1.0, dur: 3.6, x: 960, y: 790, k: 'Toyota Camry 2019 • VIN', v: '4T1B11HK5KU123456', s: 'عداد 103,513 كم • ECU', tone: 'ok' }] },

  { id: 'home', narr: 'n07', chapter: '05', kicker: 'Dashboard', title: 'كل الأدوات في مكان واحد', en: 'Vehicle status & tools hub',
    beats: ['c2_scroll_overview', { n: 'c2_overview', w: 1.2 }, 'c2_scroll_tools', { n: 'c2_tools', w: 1.4 }] },

  { id: 'scan', narr: 'n08', chapter: '06', kicker: 'Comprehensive scan', title: 'فحص شامل لكل الأنظمة', en: 'Read-only, system by system',
    bullets: [{ icon: I.insights, ar: 'اكتشاف وحدات التحكم المدعومة', en: 'Supported ECU discovery' }, { icon: I.check, ar: 'قراءة فقط — دون تعديل', en: 'Read-only' }],
    beats: [{ n: 'c3_home', w: 0.5 }, 'c3_to_scanner', { n: 'c3_scanner', w: 0.8 }, { n: 'c3_scan', speed: 1.0, zoomFrames: [195, 520, 1.3] }] },

  { id: 'critical', narr: 'n09', chapter: '06', kicker: 'Critical fault', title: 'تنبيه فوري للأعطال الحرجة', en: 'Critical fault notification',
    beats: [{ n: 'c3_result', w: 1, sfx: { s: 'scan_done', at: 0 } }, { n: 'c3_banner', w: 2.2, zoom: [195, 130, 1.55], sfx: { s: 'critical', at: 0.15 } }, 'c3_ack', 'c3_swipe_snack', { n: 'c3_result_clean', w: 0.8 }],
    cards: [{ beat: 'c3_banner', dt: 0.5, dur: 3.5, x: 960, y: 770, k: 'B0001 • SRS', v: 'عطل حرج في الوسادة الهوائية', tone: 'err' }] },

  { id: 'results', narr: 'n10', chapter: '07', kicker: 'Scan results', title: 'نتيجة واضحة لكل نظام', en: 'Confirmed · pending · permanent faults',
    bullets: [{ icon: I.warn, ar: 'مؤكدة ومعلّقة ودائمة', en: 'Confirmed / pending / permanent' }, { icon: I.memory, ar: 'المحرك، ناقل الحركة، ABS، الوسائد', en: 'Engine, TCM, ABS, SRS' }, { icon: I.timeline, ar: 'إطار التجميد وMode 06', en: 'Freeze frame & Mode 06' }],
    beats: ['c3_res_scroll_0', { n: 'c3_sec_0', w: 1.6, zoom: [195, 330, 1.3] }, 'c3_res_scroll_1', { n: 'c3_sec_1', w: 1.2 }, 'c3_res_scroll_2', { n: 'c3_sec_2', w: 1.2 }, 'c3_res_scroll_3', { n: 'c3_sec_3', w: 1 }, 'c3_res_scroll_5', { n: 'c3_sec_5', w: 1.2 }, 'c3_res_scroll_6', { n: 'c3_sec_6', w: 1.2 }, 'c3_res_scroll_7', { n: 'c3_sec_7', w: 1.2 }, 'c3_to_systems', { n: 'c3_systems', w: 1.6 }],
    cards: [{ beat: 'c3_sec_0', dt: 0.6, dur: 3.4, x: 960, y: 780, k: 'Scan summary', v: '5 مؤكدة • 1 معلّقة • 1 دائمة', tone: 'warn' }] },

  { id: 'faults', narr: 'n11', chapter: '08', kicker: 'Fault analysis', title: 'افهم كل عطل', en: 'Meaning, severity, causes & fixes',
    bullets: [{ icon: I.warn, ar: 'تصنيف الخطورة', en: 'Severity classification' }, { icon: I.psychology, ar: 'أسباب محتملة وحلول', en: 'Causes & repair tips' }],
    beats: ['c3_back_systems', 'c3_back_home', 'c3_to_faults', { n: 'c3_faults', w: 1.2 }, 'c3_faults_up', 'c3_to_details', { n: 'c3_details', w: 1.6, zoom: [195, 330, 1.3] }, 'c3_details_scroll', { n: 'c3_details2', w: 1.3 }, 'c3_details_scroll2', { n: 'c3_details3', w: 1.3 }] },

  { id: 'live', narr: 'n12', chapter: '09', kicker: 'Live data', title: 'بيانات سيارتك لحظة بلحظة', en: 'Real-time sensors on animated gauges',
    bullets: [{ icon: I.speed, ar: 'الدوران والسرعة والحمل', en: 'RPM · speed · load' }, { icon: I.thermo, ar: 'حرارة سائل التبريد', en: 'Coolant temperature' }, { icon: I.battery, ar: 'جهد البطارية والوقود', en: 'Battery voltage · fuel' }],
    beats: ['c4_scroll_tools', 'c4_to_live', { n: 'c4_live_fill' }, { n: 'c4_rev_up' }, { n: 'c4_rev_up2', zoomFrames: [195, 330, 1.25] }, { n: 'c4_rev_down' }] },

  { id: 'readings', narr: 'n13', chapter: '09', kicker: 'Charts & history', title: 'رسم بياني ومقارنة تاريخية', en: 'Sparkline charts & historical average',
    beats: ['c4_scroll_all', { n: 'c4_all', w: 1.2, zoom: [195, 420, 1.3] }, 'c4_scroll_all2', { n: 'c4_all2', w: 1.8, zoom: [195, 640, 1.35] }],
    cards: [{ beat: 'c4_all2', dt: 0.6, dur: 3.2, x: 960, y: 780, k: 'Engine RPM', v: 'المتوسط التاريخي 746', s: 'من 10 قراءات محفوظة لهذه السيارة', tone: 'ok' }] },

  { id: 'alerts', narr: 'n14', chapter: '10', kicker: 'Smart alerts', title: 'تنبيهات ذكية قبل أن يتفاقم العطل', en: 'Overheat, low fuel & charging voltage alerts',
    bullets: [{ icon: I.thermo, ar: 'ارتفاع حرارة المحرك', en: 'High engine temperature' }, { icon: I.fuel, ar: 'انخفاض الوقود', en: 'Low fuel' }, { icon: I.battery, ar: 'جهد شحن غير طبيعي', en: 'Abnormal voltage' }],
    beats: ['c4_live_top', { n: 'c4_heat', speed: 1.6, zoomFrames: [195, 600, 1.3], sfx: { s: 'warning', at: 4.4 } }, { n: 'c4_crit', speed: 1.5, sfx: { s: 'critical', at: 3.9 } }, { n: 'c4_critical', w: 2.2, zoom: [195, 260, 1.35] }, 'c4_back_home', 'c4_home_top', { n: 'c4_home_alerts', w: 1.2 }],
    cards: [{ beat: 'c4_critical', dt: 0.3, dur: 3.2, x: 960, y: 770, k: 'Coolant', v: '122°C • تنبيه حرج', tone: 'err' }] },

  { id: 'notifications', narr: 'n15', chapter: '10', kicker: 'Monitoring', title: 'مراقبة تلقائية كل 60 ثانية', en: 'Notification history & monitoring settings',
    bullets: [{ icon: I.bell, ar: 'سجل التنبيهات', en: 'Notification history' }, { icon: I.sync, ar: 'فحص الأعطال كل 60 ثانية', en: 'DTC check every 60 s' }, { icon: I.tune, ar: 'حدود تنبيه مخصصة', en: 'Custom thresholds' }],
    beats: ['c4_to_notifs', { n: 'c4_notifs', w: 1.6, zoom: [195, 420, 1.3] }, 'c4_notifs_scroll', { n: 'c4_notifs2', w: 1 }, 'c4_prefs_open', { n: 'c4_prefs', w: 0.8 }, 'c4_to_monitoring', { n: 'c4_monitoring', w: 1.6, zoom: [195, 300, 1.3] }, 'c4_mon_scroll', { n: 'c4_monitoring2', w: 1 }, 'c4_mon_scroll2', { n: 'c4_monitoring3', w: 1 }] },

  { id: 'history', narr: 'n16', chapter: '11', kicker: 'Health history', title: 'سجل كامل لجلسات الفحص', en: 'Diagnostic sessions & recurring faults',
    beats: ['c5_to_history', { n: 'c5_history', w: 1 }, 'c5_to_home', 'c5_to_diag', { n: 'c5_diag_history', w: 1.6, zoom: [195, 320, 1.25] }] },

  { id: 'ai', narr: 'n17', chapter: '12', kicker: 'Multi-session AI', title: 'تحليل ذكي عبر عدة جلسات', en: 'Recurring faults → likely root cause',
    bullets: [{ icon: I.compare, ar: 'مقارنة الجلسات', en: 'Session comparison' }, { icon: I.psychology, ar: 'السبب الجذري المرجّح', en: 'Root cause' }, { icon: I.build, ar: 'أولويات الإصلاح', en: 'Repair priorities' }],
    beats: ['c5_to_ai', { n: 'c5_ai_sessions', w: 0.8 }, 'c5_select_0', 'c5_select_1', { n: 'c5_selected', w: 0.6 }, 'c5_table_open', { n: 'c5_table', w: 1.2 }, 'c5_preview_open', { n: 'c5_preview', w: 0.8 }, 'c5_sending', { n: 'c5_result', w: 1.4, zoom: [195, 330, 1.25] }, 'c5_result_scroll_0', { n: 'c5_result2', w: 1.2 }, 'c5_result_scroll_1', { n: 'c5_result3', w: 1.2 }] },

  { id: 'assistant', narr: 'n18', chapter: '13', kicker: 'AI vehicle assistant', title: 'مساعد ذكي يعرف سيارتك', en: 'Context-aware conversations per vehicle',
    beats: ['c6_scroll_tools', 'c6_to_assistant', { n: 'c6_assistant_home', w: 1.3 }, 'c6_to_chat', { n: 'c6_chat_empty', w: 0.5 }, 'c6_type', { n: 'c6_typed', w: 0.5 }] },

  { id: 'answer', narr: 'n19', chapter: '13', kicker: 'Evidence-based answers', title: 'إجابات مبنية على الأدلة', en: 'History · maintenance · live data',
    bullets: [{ icon: I.history, ar: 'سجل الفحوصات', en: 'Diagnostic history' }, { icon: I.build, ar: 'سجل الصيانة', en: 'Maintenance records' }, { icon: I.chart, ar: 'القراءات الحية', en: 'Live sensor data' }],
    beats: ['c6_thinking', { n: 'c6_stream', speed: 1.4 }, { n: 'c6_answer', w: 1.2 }, 'c6_answer_scroll_0', { n: 'c6_answer2', w: 1.2 }, 'c6_answer_scroll_1', { n: 'c6_answer3', w: 1.2 }, 'c6_answer_scroll_2', { n: 'c6_answer4', w: 1.2 }, 'c6_answer_scroll_3', { n: 'c6_answer5', w: 1.2 }, 'c6_to_maintenance', { n: 'c6_maintenance', w: 0.8 }] },

  { id: 'maintenance', narr: 'n20', chapter: '14', kicker: 'Maintenance', title: 'صيانة في وقتها', en: 'Mileage-based reminders & history',
    bullets: [{ icon: I.warn, ar: 'المتأخر والقادم', en: 'Overdue & upcoming' }, { icon: I.build, ar: 'تقدم كل بند', en: 'Progress indicators' }, { icon: I.history, ar: 'سجل الصيانة', en: 'Maintenance history' }],
    beats: [{ n: 'c7_maint', w: 1.3, zoom: [195, 260, 1.3] }, 'c7_maint_scroll_0', { n: 'c7_maint2', w: 1.2 }, 'c7_maint_scroll_1', { n: 'c7_maint3', w: 1.2 }, 'c7_maint_scroll_2', { n: 'c7_maint4', w: 1 }, 'c7_maint_scroll_3', { n: 'c7_maint5', w: 1 }, 'c7_menu_open', { n: 'c7_item_menu', w: 1 }] },

  { id: 'baseline', narr: 'n21', chapter: '15', kicker: 'Health baseline', title: 'يعرف الطبيعي لسيارتك', en: 'Deviation & degradation detection',
    bullets: [{ icon: I.timeline, ar: 'قيم مرجعية خاصة بالمركبة', en: 'Vehicle-specific reference' }, { icon: I.insights, ar: 'كشف الانحراف التدريجي', en: 'Gradual degradation' }, { icon: I.compare, ar: 'قبل الإصلاح وبعده', en: 'Pre/post-repair' }],
    beats: ['c7_back_maint', 'c7_to_baseline', { n: 'c7_baseline_local', w: 0.7 }, 'c7_baseline_fetch', { n: 'c7_baseline', w: 1.5, zoom: [195, 330, 1.25] }, 'c7_base_scroll_0', { n: 'c7_baseline2', w: 1.5, zoom: [195, 300, 1.3] }, 'c7_base_scroll_1', { n: 'c7_baseline3', w: 1.8, zoom: [195, 230, 1.32] }, 'c7_base_scroll_2', { n: 'c7_baseline4', w: 0.8 }],
    cards: [{ beat: 'c7_baseline2', dt: 0.6, dur: 3.0, x: 960, y: 790, k: 'LTFT deviation', v: '+200% عن المرجع', s: 'انحراف تدريجي — يتوافق مع P0171', tone: 'warn' },
      { beat: 'c7_baseline3', dt: 0.6, dur: 3.2, x: 960, y: 790, k: 'Pre / post repair', v: 'STFT 9.8% → 1.6%', s: 'بعد استبدال حساس الأكسجين', tone: 'ok' }] },

  { id: 'health', narr: 'n22', chapter: '16', kicker: 'Health score', title: 'درجة صحة واحدة واضحة', en: 'Systems, factors & recommendations',
    bullets: [{ icon: I.health, ar: 'تقييم شامل', en: 'Overall evaluation' }, { icon: I.memory, ar: 'حالة كل نظام', en: 'Per-system status' }, { icon: I.chart, ar: 'تطوّر الدرجة', en: 'Score over time' }],
    beats: ['c7_back_baseline', 'c7_to_health', 'c7_health_anim', { n: 'c7_health', w: 1.4, zoom: [195, 300, 1.25] }, 'c7_health_scroll_0', { n: 'c7_health2', w: 1.1 }, 'c7_health_scroll_1', { n: 'c7_health3', w: 1.1 }, 'c7_health_scroll_2', { n: 'c7_health4', w: 1 }, 'c7_health_scroll_3', { n: 'c7_health5', w: 1 }] },

  { id: 'reports', narr: 'n23', chapter: '17', kicker: 'PDF reports', title: 'تقرير احترافي بلمسة', en: 'Generate, preview & share',
    bullets: [{ icon: I.pdf, ar: 'تشخيص، صحة، صيانة، ذكاء', en: 'Diagnostic · health · maintenance · AI' }, { icon: I.share, ar: 'معاينة ومشاركة', en: 'Preview & share' }],
    beats: ['c8_scroll_tools', 'c8_to_reports', { n: 'c8_reports', w: 1 }, 'c8_reports_scroll', { n: 'c8_reports2', w: 0.8 }, 'c8_reports_up', 'c8_options_open', { n: 'c8_options', w: 0.9 }, 'c8_generating', { n: 'c8_preview', w: 1.6, zoom: [195, 380, 1.3] }, 'c8_preview_scroll_0', { n: 'c8_preview2', w: 1 }, { n: 'c8_shared', w: 0.6 }] },

  { id: 'more', narr: 'n24', chapter: '18', kicker: 'And more', title: 'والمزيد', en: 'Systems · trips · sync · light & dark',
    bullets: [{ icon: I.memory, ar: 'أنظمة المركبة', en: 'Vehicle systems' }, { icon: I.route, ar: 'سجل الرحلات', en: 'Trip history' }, { icon: I.sync, ar: 'المزامنة مع الخادم', en: 'Server sync' }, { icon: I.settings, ar: 'الوضع الفاتح والداكن', en: 'Light & dark' }],
    beats: [{ n: 'c8_systems', w: 0.8 }, { n: 'c8_trips', w: 0.9, xfade: 0.3 }, { n: 'c8_sync', w: 0.7, xfade: 0.3 }, { n: 'c8_settings', w: 0.6, xfade: 0.3 }, 'c8_theme_light', { n: 'c8_settings_light', w: 0.5 }, { n: 'c8_home_light', w: 1.2, xfade: 0.35 }] },

  { id: 'recap', trio: ['c4_live', 'c6_answer', 'c7_health'], minDur: 6.5, title: null, recap: true },

  { id: 'close', narr: 'n25', brand: { kind: 'close' }, minDur: 8.5, narrDelay: 0.6, sfx: [{ at: 0.1, s: 'whoosh' }, { at: 4.3, s: 'impact' }] },
];

// --------------------------------------------------------------------------
export const PROMO = [
  { id: 'p_hook', narr: 'p00', titleOnly: { ar: 'سيارتك تتكلم… هل تفهمها؟', en: 'Your car is talking. Do you understand it?' }, minDur: 3.6,
    beats: [{ n: 'c3_banner', w: 1, zoom: [195, 140, 1.45] }], sfx: [{ at: 0.05, s: 'rise' }, { at: 1.3, s: 'critical' }] },
  { id: 'p_brand', narr: 'p01', brand: { kind: 'open' }, minDur: 3.6, narrDelay: 0.9, sfx: [{ at: 0.2, s: 'impact' }] },
  { id: 'p_connect', narr: 'p02', kicker: 'Connect', title: 'اتصال بلمسة', en: 'Freematics ONE+ over Bluetooth', minDur: 5,
    beats: [{ n: 'c1_found', w: 1, hl: 'freematics' }, { n: 'c1_connecting', speed: 1.6, sfx: { s: 'connect', at: 1.2 } }, { n: 'c1_detect_ok', w: 1.2, xfade: 0.3, zoom: [195, 330, 1.35] }] },
  { id: 'p_scan', narr: 'p03', kicker: 'Diagnose', title: 'فحص شامل وأعطال حرجة', en: 'Every system, every fault', minDur: 5,
    beats: [{ n: 'c3_scan', speed: 2.6 }, { n: 'c3_sec_0', w: 1, xfade: 0.25, zoom: [195, 330, 1.3] }, { n: 'c3_details', w: 1, xfade: 0.25 }] },
  { id: 'p_live', narr: 'p04', kicker: 'Monitor', title: 'مراقبة لحظية وتنبيهات ذكية', en: 'Live gauges & smart alerts', minDur: 5,
    beats: [{ n: 'c4_rev_up', speed: 1.5 }, { n: 'c4_crit', speed: 2.5, sfx: { s: 'critical', at: 2.34 } }, { n: 'c4_critical', w: 1, zoom: [195, 200, 1.3] }] },
  { id: 'p_ai', narr: 'p05', kicker: 'Understand', title: 'مساعد ذكي يعرف سيارتك', en: 'Evidence-based AI answers', minDur: 5.2,
    beats: [{ n: 'c6_stream', speed: 3.2 }, { n: 'c6_answer2', w: 1, xfade: 0.25 }, { n: 'c5_result', w: 1, xfade: 0.25 }] },
  { id: 'p_health', narr: 'p06', kicker: 'Maintain', title: 'صيانة وصحة وتقارير', en: 'Maintenance · health score · PDF', minDur: 5.2,
    beats: [{ n: 'c7_maint', w: 1 }, { n: 'c7_health', w: 1, xfade: 0.25 }, { n: 'c8_preview', w: 1, xfade: 0.25 }] },
  { id: 'p_trio', trio: ['c4_live', 'c6_answer', 'c7_health'], minDur: 3.8, recap: true },
  { id: 'p_end', narr: 'p07', brand: { kind: 'close' }, minDur: 7.5, narrDelay: 0.3, sfx: [{ at: 0.1, s: 'whoosh' }, { at: 4.1, s: 'impact' }] },
];
