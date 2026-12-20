// لقطات فيديو «حالات الأعطال» (out_faults/manifest_ch7x.json وch80).
export const BEATS = {
  F02: { beats: [{ n: 'c71_tools', w: 1, hl: 'c71_tile' }, 'c71_open', { n: 'c71_screen', w: 1.8, hl: 'c71_btn' }] },
  F03: { beats: [{ n: 'c72_tools', w: 0.6 }, 'c72_open', { n: 'c72_screen', w: 2, hl: 'c72_btn' }] },
  F04: { beats: [{ n: 'c73_screen', w: 0.8 }, 'c73_reading', { n: 'c73_busy', w: 1.6, zoom: [195, 330, 1.2] }] },
  F05: { beats: [{ n: 'c73_healthy_pending', w: 1 }, { n: 'c73_healthy', w: 1.8, xfade: 0.5, hl: 'c73_note' }] },
  F06: { beats: ['c74_reading', { n: 'c74_busy', w: 0.6 }, { n: 'c74_pending', w: 2, hl: 'c74_pending_bar' }] },
  F07: { beats: [{ n: 'c74_banner', w: 2, zoom: [195, 150, 1.25] }, 'c74_ack', { n: 'c74_done', w: 0.8 }] },
  F08: { beats: [{ n: 'c74_done', w: 1, hl: 'c74_header' }, 'c74_cards_scroll_0', { n: 'c74_cards_0', w: 1 }, 'c74_cards_scroll_1', { n: 'c74_cards_1', w: 1 }] },
  F09: { beats: [{ n: 'c74_related', w: 2.4, hl: 'c74_related_rect' }, { n: 'c74_cards_2', w: 0.8, xfade: 0.5 }] },
  F10: { beats: [{ n: 'c75_card', w: 0.9, hl: 'c75_card_rect' }, 'c75_to_details', { n: 'c75_details', w: 1 }, { n: 'c75_sec_0', w: 1, xfade: 0.5 }, { n: 'c75_sec_1', w: 0.9, xfade: 0.5 }, { n: 'c75_sec_2', w: 0.9, xfade: 0.5 }] },
  F11: { beats: [{ n: 'c75_tech', w: 1.4 }, 'c75_tech_scroll', { n: 'c75_tech2', w: 1.4 }] },
  F12: { beats: [{ n: 'c76_failed', w: 2, hl: 'c76_banner' }, 'c76_retry', { n: 'c76_recovered', w: 1.2 }] },
  F13: { beats: [{ n: 'c77_busy', w: 0.6 }, { n: 'c77_error', w: 2.4, hl: 'c77_banner' }] },
  F14: { beats: [{ n: 'c78_screen', w: 0.8 }, { n: 'c78_stale', w: 2.2, xfade: 0.5, hl: 'c78_notice' }] },
  F15: { beats: ['c79_to_card', { n: 'c79_card', w: 2.4, hl: 'c79_tag' }] },
  F16: { beats: [{ n: 'c80_clear_btn', w: 0.6 }, 'c80_dlg1_open', { n: 'c80_dlg1', w: 0.7 }, { n: 'c80_dlg2', w: 0.9, xfade: 0.4 }, 'c80_clearing',
    { n: 'c80_result', w: 1.4, hl: 'c80_result_rect' }, { n: 'c80f_screen', w: 1.2, xfade: 0.5 }] },
};

export const BRAND = {
  F01: { lines: [{ text: 'الأعطال', big: true }, { text: 'من قراءة الأكواد إلى فهم سببها وما تفعله بعدها.' }],
    starts: [0.4, 1.5, 3.0, 4.6] },
  F17: { lines: [{ text: 'الكود بداية التشخيص، لا نهايته', big: true }, { text: 'اقرأ، افهم السبب المرجّح، ثم تحقّق فعلياً قبل أي إصلاح.' }],
    starts: [0.3, 1.2, 2.6, 4.0] },
};
