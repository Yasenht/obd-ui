// لقطات فيديو «حالات المزامنة مع الخادم» (out_sync/manifest_ch6x.json).
export const BEATS = {
  Y02: { beats: [{ n: 'c61_tools', w: 1.3, hl: 'c61_tile' }, 'c61_open', { n: 'c61_screen', w: 1.2 }] },
  Y03: { beats: [{ n: 'c61_screen', w: 1.2, hl: 'c61_empty' }, 'c61_tap', { n: 'c61_snack', w: 1.4 }] },
  Y04: { beats: [{ n: 'c61_snack', w: 0.4 }, 'c61_info_open', { n: 'c61_info', w: 2.4, zoom: [195, 640, 1.2] }] },
  Y05: { beats: [{ n: 'c62_screen', w: 1.2, hl: 'c62_counter' }, 'c62_to_err', { n: 'c62_error', w: 1.8, hl: 'c62_err' }] },
  Y06: { beats: ['c62_top', 'c62_tap1', { n: 'c62_nothing_sent', w: 2, zoom: [195, 760, 1.2] }] },
  Y07: { beats: ['c62_syncing_anim', { n: 'c62_syncing', w: 1.2 }, { n: 'c62_sent', w: 1.2 }, { n: 'c62_done', w: 1 }] },
  Y08: { beats: [{ n: 'c63_screen', w: 0.8 }, 'c63_to_err', { n: 'c63_error', w: 2, hl: 'c63_err' }] },
  Y09: { beats: [{ n: 'c64_screen', w: 0.8 }, 'c64_to_err', { n: 'c64_error', w: 2, hl: 'c64_err' }] },
  Y10: { beats: [{ n: 'c65_screen', w: 1.1, hl: 'c65_counter' }, 'c65_to_retry', { n: 'c65_failed', w: 2, hl: 'c65_msg' }] },
  Y11: { beats: ['c65_del_open', { n: 'c65_del_dialog', w: 1.8 }, 'c65_del_confirm', { n: 'c65_deleted', w: 1 }] },
  Y12: { beats: [{ n: 'c65_before_retry', w: 1 }, 'c65_retry_anim', { n: 'c65_retried', w: 1.2 }, { n: 'c65_after', w: 1, xfade: 0.5 }] },
  Y13: { beats: [{ n: 'c66_screen', w: 0.8 }, 'c66_to_tag', { n: 'c66_tag', w: 2, hl: 'c66_tag_rect' }] },
};

export const BRAND = {
  Y01: { lines: [{ text: 'المزامنة مع الخادم', big: true }, { text: 'ماذا يحدث لبياناتك حين ينقطع الاتصال أو يرفضها الخادم.' }],
    starts: [0.4, 1.5, 3.0, 4.6] },
  Y14: { lines: [{ text: 'لا يضيع شيء مما سجّلته', big: true }, { text: 'يبقى على هاتفك حتى يقبله الخادم، والقرار لك فيما يُرفض.' }],
    starts: [0.3, 1.2, 2.6, 4.0] },
};
