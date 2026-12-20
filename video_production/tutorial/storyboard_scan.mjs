// لقطات كل مشهد في فيديو «حالات الفحص الشامل» (أسماؤها في out_scan/manifest_ch2x.json).
// صيغة الإيقاعات كما في storyboard_v2.mjs.

export const BEATS = {
  S02: { beats: [{ n: 'c21_home', w: 1.4, hl: 'scan_tool' }, 'c21_to_scanner', { n: 'c21_scanner', w: 1.2 }] },
  S03: { beats: [{ n: 'c21_scanner', w: 1.3, hl: 'c21_start' }, 'c21_scroll_empty', { n: 'c21_empty', w: 1.4, hl: 'c21_empty_card' }] },
  S04: { beats: [{ n: 'c22_home', w: 0.6 }, 'c22_to_scanner', { n: 'c22_scanner', w: 1.4, hl: 'c22_card' }, 'c22_scroll_reason', { n: 'c22_reason', w: 1.4, hl: 'c22_reason_rect' }] },
  S05: { beats: [{ n: 'c23_scanner', w: 1.6, hl: 'c23_card' }, 'c23_scroll_reason', { n: 'c23_reason', w: 1.4 }] },

  S06: { beats: [{ n: 'c25_scanner', w: 0.8 }, 'c25_uds_on', { n: 'c25_uds', w: 1.6, hl: 'c25_uds_rect' }] },
  S07: { beats: ['c24_scroll_start', { n: 'c24_scan', zoom: [195, 330, 1.22] }, { n: 'c24_result', w: 0.5 }] },
  S08: { beats: ['c26_running', { n: 'c26_scanning', w: 0.6 }, 'c26_dialog_open', { n: 'c26_dialog', w: 1.8 }, 'c26_stay', { n: 'c26_after_stay', w: 0.5 }] },
  S09: { beats: [{ n: 'c26_after_stay', w: 0.9, hl: 'c26_cancel_btn' }, 'c26_cancelling_anim', { n: 'c26_cancelling', w: 0.7 }, { n: 'c26_cancelled', w: 0.7 },
    'c26_to_notice', { n: 'c26_cancel_notice', w: 1.6, hl: 'c26_notice' }] },
  S09B: { beats: [{ n: 'c31_late', w: 0.9 }, 'c31_cancelling_anim', { n: 'c31_cancelling', w: 0.7 }, { n: 'c31_cancelled', w: 0.8 },
    'c31_to_notice', { n: 'c31_cancel_notice', w: 1.6, hl: 'c31_notice' }] },

  S10: { beats: [{ n: 'c24_result', w: 0.9 }, { n: 'c24_banner', w: 1.6, zoom: [195, 150, 1.25] }, 'c24_ack', { n: 'c24_result_clean', w: 0.9 }] },
  S11: { beats: ['c24_to_sec_0', { n: 'c24_sec_0', w: 1 }, { n: 'c24_sec_1', w: 1, xfade: 0.5 }, { n: 'c24_sec_2', w: 1, xfade: 0.5 },
    { n: 'c24_sec_3', w: 0.9, xfade: 0.5 }, { n: 'c24_sec_4', w: 0.9, xfade: 0.5 }, { n: 'c24_sec_5', w: 0.9, xfade: 0.5 }] },
  S12: { beats: [{ n: 'c24_sec_6', w: 1.3, xfade: 0.5 }, { n: 'c24_sec_7', w: 1.2, xfade: 0.5 }, { n: 'c24_sec_8', w: 1.2, xfade: 0.5 }] },
  S13: { beats: ['c24_scroll_clear', { n: 'c24_clear_btn', w: 0.5 }, 'c24_dlg1_open', { n: 'c24_dlg1', w: 1.2 }, 'c24_dlg2_open', { n: 'c24_dlg2', w: 0.6 },
    'c24_dlg2_check', { n: 'c24_dlg2_checked', w: 1 }, 'c24_dlg_cancel'] },
  S14: { beats: [{ n: 'c25_scan', speed: 1.6 }, { n: 'c25_result_clean', w: 1.3, hl: 'c25_header' }, { n: 'c25_systems', w: 0.9, xfade: 0.5 }, { n: 'c25_faults', w: 0.9, xfade: 0.5 }] },
  S15: { beats: [{ n: 'c27_scan', speed: 1.6 }, { n: 'c27_result', w: 0.6 }, 'c27_to_notice', { n: 'c27_notice', w: 1.5, zoom: [195, 420, 1.2] }, { n: 'c27_steps', w: 1.3, xfade: 0.5 }] },
  S16: { beats: ['c28_scan', { n: 'c28_result', w: 0.7 }, 'c28_to_notice', { n: 'c28_notice', w: 1.8, zoom: [195, 420, 1.2] }] },

  S17: { beats: [{ n: 'c29_scan', speed: 1.8 }, 'c29_scroll_top', { n: 'c29_mismatch', w: 1.6, zoom: [195, 330, 1.18] }, 'c29_to_reason', { n: 'c29_reason', w: 1.1 }] },
  S18: { beats: [{ n: 'c30_scanner', w: 0.8 }, 'c30_running', { n: 'c30_rescanning', w: 1.8, hl: 'c30_prev_notice' }] },
  S19: { beats: ['c30_scroll_top', { n: 'c30_disconnected', w: 2.6, hl: 'c30_disc_card' }] },
};

export const BRAND = {
  S01: { lines: [{ text: 'الفحص الشامل', big: true }, { text: 'كل الحالات التي قد تراها في شاشته، وماذا تعني كل واحدة.' }],
    starts: [0.4, 1.5, 3.0, 4.6] },
  S20: { lines: [{ text: 'يقرأ فقط، ولا يغيّر شيئاً في سيارتك', big: true }, { text: 'وما لم يُقرأ لا يُعرض سليماً أبداً.' }],
    starts: [0.3, 1.2, 2.6, 4.0] },
};
