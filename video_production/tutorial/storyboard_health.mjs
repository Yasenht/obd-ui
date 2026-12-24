// لقطات فيديو «حالات الصحة» (out_health/manifest_ch4x.json).
export const BEATS = {
  H02: { beats: [{ n: 'c41_tools', w: 1.1, hl: 'c41_tile' }, 'c41_open', { n: 'c41_screen', w: 1.8, hl: 'c41_empty' }] },
  H03: { beats: ['c41_loading', { n: 'c41_nodata', w: 1.6, hl: 'c41_nodata_rect' }, 'c41_to_dtc', { n: 'c41_dtc_empty', w: 1.2 }] },
  H04: { beats: [{ n: 'c42_tools', w: 0.6 }, 'c42_open', { n: 'c42_screen', w: 2.2, hl: 'c42_err' }] },
  H05: { beats: [{ n: 'c43_tools', w: 0.6, hl: 'c43_tile' }, 'c43_open', { n: 'c43_screen', w: 2.4, hl: 'c43_score' }] },
  H06: { beats: ['c43_to_sec_0', { n: 'c43_sec_0', w: 1.1 }, { n: 'c43_sec_1', w: 0.9, xfade: 0.5 }, { n: 'c43_sec_2', w: 0.9, xfade: 0.5 }, { n: 'c43_sec_4', w: 0.9, xfade: 0.5 }] },
  H07: { beats: ['c43_to_sec_5', { n: 'c43_sec_5', w: 1.2 }, { n: 'c43_sec_6', w: 1.4, xfade: 0.5 }] },
  H08: { beats: [{ n: 'c43_sec_7', w: 1.4 }, { n: 'c43_sec_8', w: 1.6, xfade: 0.5 }] },
  H09: { beats: [{ n: 'c43_sec_9', w: 1, xfade: 0.5 }, { n: 'c43_sec_10', w: 0.9, xfade: 0.5 }, { n: 'c43_sec_11', w: 0.9, xfade: 0.5 }, { n: 'c43_sec_12', w: 0.9, xfade: 0.5 }] },
  H10: { beats: [{ n: 'c44_btn', w: 0.6 }, 'c44_scanning_anim', { n: 'c44_scanning', w: 0.8 }, { n: 'c44_after', w: 1 }, 'c44_to_dtc', { n: 'c44_dtc', w: 1.4, hl: 'c44_hist' }] },
  H11: { beats: ['c47_to_verify', { n: 'c47_unverified', w: 1.2, hl: 'c47_unv' }, 'c47_verifying', { n: 'c47_verified', w: 1.6, hl: 'c47_result' }] },
  H12: { beats: [{ n: 'c45_report_card', w: 0.9 }, 'c45_saving', { n: 'c45_saved_device', w: 1.1 }, 'c45_saving2', { n: 'c45_saved_server', w: 1.4 }] },
  H13: { beats: ['c45_tap', { n: 'c45_error', w: 2.4, hl: 'c45_err' }] },
  H14: { beats: [{ n: 'c46_unavailable', w: 1.6, hl: 'c46_un' }, { n: 'c46_insufficient', w: 1.6, xfade: 0.5, hl: 'c46_ins' }] },
  H15: { beats: ['c47_menu_open', { n: 'c47_menu', w: 0.6 }, 'c47_method_open', { n: 'c47_method', w: 1.4 }, 'c47_del_open', { n: 'c47_del_dialog', w: 1.4 }] },
};

export const BRAND = {
  H01: { lines: [{ text: 'صحة المركبة', big: true }, { text: 'تقييم مبني على ما قُرئ فعلاً من سيارتك، وحدوده مكتوبة بوضوح.' }],
    starts: [0.4, 1.5, 3.0, 4.6] },
  H16: { lines: [{ text: 'لا درجة بلا بيانات', big: true }, { text: 'كل رقم يأتي من قراءة حقيقية، ومعه ثقته وتغطيته.' }],
    starts: [0.3, 1.2, 2.6, 4.0] },
};
