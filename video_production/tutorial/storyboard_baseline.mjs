// لقطات فيديو «حالات خط الأساس» (out_baseline/manifest_ch5x.json).
export const BEATS = {
  B02: { beats: [{ n: 'c53_tools', w: 1.2, hl: 'c53_tile' }, 'c53_open', { n: 'c53_screen', w: 1.8 }] },
  B03: { beats: [{ n: 'c51_tools', w: 0.6 }, 'c51_open', { n: 'c51_screen', w: 2, hl: 'c51_empty' }] },
  B04: { beats: [{ n: 'c52_screen', w: 1, hl: 'c52_server' }, 'c52_to_local', { n: 'c52_local', w: 1, hl: 'c52_chip' }, 'c52_to_cmp', { n: 'c52_cmp', w: 1, hl: 'c52_nolive' }] },
  B05: { beats: [{ n: 'c54_screen', w: 0.6 }, 'c54_to_local', { n: 'c54_local', w: 1.2, hl: 'c54_chip' }, { n: 'c54_local2', w: 1.2, xfade: 0.5 }] },
  B06: { beats: ['c55_to_local', { n: 'c55_provisional', w: 2.4, hl: 'c55_chip1' }] },
  B07: { beats: [{ n: 'c55_sufficient', w: 1.4, hl: 'c55_chip2' }, 'c55_to_refs', { n: 'c55_refs', w: 1.4 }] },
  B08: { beats: ['c55_to_cmp', { n: 'c55_cmp', w: 1.4 }, 'c55_cmp_scroll', { n: 'c55_cmp2', w: 1.2 }] },
  B09: { beats: ['c56_to_notice', { n: 'c56_faults', w: 2.4, hl: 'c56_notice' }] },
  B10: { beats: [{ n: 'c55_actions', w: 0.9 }, 'c55_sending_anim', { n: 'c55_sending', w: 0.8 }, { n: 'c55_sent', w: 1 }, { n: 'c55_after_submit', w: 1, xfade: 0.5 }] },
  B11: { beats: ['c53_fetching_anim', { n: 'c53_fetching', w: 0.9 }, { n: 'c53_established', w: 1.8, hl: 'c53_chip' }] },
  B12: { beats: ['c53_to_sec_0', { n: 'c53_sec_0', w: 1.2 }, { n: 'c53_sec_1', w: 1, xfade: 0.5 }, { n: 'c53_sec_2', w: 1, xfade: 0.5 }] },
  B13: { beats: [{ n: 'c57_err_fetching', w: 0.6 }, { n: 'c57_stale', w: 2.2, hl: 'c57_banner' }] },
  B14: { beats: [{ n: 'c57_ins_fetching', w: 0.6 }, { n: 'c57_insufficient', w: 2.2, hl: 'c57_chip' }] },
  B15: { beats: [{ n: 'c56_reset_btn', w: 0.6 }, 'c56_dlg_open', { n: 'c56_dialog', w: 1.6 }, 'c56_confirm', { n: 'c56_after_reset', w: 1.2 }] },
};

export const BRAND = {
  B01: { lines: [{ text: 'خط الأساس', big: true }, { text: 'كيف يتعلّم التطبيق ما هو طبيعي لسيارتك، ليكشف ما يتغيّر.' }],
    starts: [0.4, 1.5, 3.0, 4.6] },
  B16: { lines: [{ text: 'سيارتك تُقارن بنفسها', big: true }, { text: 'لا بأرقام عامة. والحكم النهائي على الانحرافات للخادم.' }],
    starts: [0.3, 1.2, 2.6, 4.0] },
};
