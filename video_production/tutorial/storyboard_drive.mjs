// لقطات فيديو «حالات وضع القيادة» (out_drive/manifest_ch8x.json وch9x).
export const BEATS = {
  D02: { beats: ['c82_open', { n: 'c82_screen', w: 2.4 }] },
  D03: { beats: ['c83_open', { n: 'c83_screen', w: 1.4 }, 'c83_photo_open', { n: 'c83_photo', w: 1 }, 'c83_show'] },
  D04: { beats: ['c83_loading', { n: 'c83_ready', w: 0.8 }, { n: 'c83_idle', speed: 1 }] },
  D05: { beats: ['c84_dock', { n: 'c84_panel', w: 0.4 }, 'c84_view_front', 'c84_view_right', 'c84_view_rear', 'c84_view_top', 'c84_view_interior', 'c84_view_frontThreeQuarter', 'c84_rotate'] },
  D06: { beats: ['c84_full', { n: 'c84_fullscreen', w: 0.8 }, 'c84_full_exit'] },
  D07: { beats: ['c85_dock', { n: 'c85_panel', w: 0.4 }, 'c85_color1', 'c85_color2', 'c85_matte', 'c85_wheels_tab', 'c85_rim2', 'c85_chrome', 'c85_save', { n: 'c85_saved', w: 0.6 }] },
  D08: { beats: ['c86_dock', { n: 'c86_panel', w: 0.4 }, 'c86_scene_night_city', 'c86_scene_coast_sunset', 'c86_scene_desert', 'c86_scene_white_studio', 'c86_scene_home_garage'] },
  D09: { beats: ['c87_dock', { n: 'c87_panel', w: 0.4 }, 'c87_door', 'c87_hood', 'c87_head', 'c87_hazard', 'c87_spin', 'c87_steer'] },
  D10: { beats: ['c88_dock', { n: 'c88_panel', w: 0.6 }, 'c88_markers', 'c88_sheet_open', { n: 'c88_sheet', w: 1.4 }] },
  D11: { beats: ['c89_pullaway', 'c89_accel', { n: 'c89_road', w: 0.6 }] },
  D11B: { beats: ['c89_cruise', { n: 'c89_road', w: 1.6, zoom: [195, 610, 1.3] }] },
  D11C: { beats: ['c89_hot', { n: 'c89_coolant_warn', w: 1.6, zoom: [195, 610, 1.3] }, 'c89_cool'] },
  D11D: { beats: ['c89_full', { n: 'c89_hud', w: 0.8 }, 'c89_full_exit'] },
  D12: { beats: ['c89_passenger', { n: 'c89_passenger_on', w: 0.8 }] },
  D13: { beats: ['c89_sheet_low', { n: 'c89_cameras', w: 1 }, 'c89_cam_low', 'c89_sheet_wheel', 'c89_cam_wheel', 'c89_sheet_top', 'c89_cam_top', 'c89_sheet_chase', 'c89_cam_chase'] },
  D14: { beats: ['c89_brake', 'c89_stop', 'c89_engine_off', 'c89_back_garage', { n: 'c89_parked', w: 0.5 }] },
  D15: { beats: ['c90_signals', { n: 'c90_parked', w: 1 }] },
  D16: { beats: ['c90_moving', { n: 'c90_door_warning', w: 0.6 }, 'c90_braking', { n: 'c90_brake', w: 0.5 }] },
  D17: { beats: ['c91_sheet_open', { n: 'c91_sheet', w: 0.8 }, 'c91_sheet_scroll_0', { n: 'c91_sheet_0', w: 0.6 }, 'c91_sheet_scroll_1', { n: 'c91_sheet_1', w: 0.6 }, 'c91_night'] },
  D17B: { beats: ['c91_sheet_min_open', 'c91_minimal_pick', 'c91_minimal', { n: 'c91_minimal_road', w: 0.6 }] },
  D18: { beats: ['c91_lost', { n: 'c91_data_lost', w: 1.8 }] },
  D19: { beats: ['c91_still', { n: 'c91_still_locked', w: 1.2 }] },
  D20: { beats: ['c91_basic_pick', { n: 'c91_basic', w: 2 }] },
};

export const BRAND = {
  D01: { lines: [{ text: 'وضع القيادة', big: true }, { text: 'سيارتك بمجسّم ثلاثي الأبعاد، يتحرك حين تتحرك.' }],
    starts: [0.4, 1.5, 3.0, 4.6] },
  D21: { lines: [{ text: 'الأرقام من سيارتك', big: true }, { text: 'والطريق والمشهد محاكاة. ولا يُرسل أي أمر إلى سيارتك.' }],
    starts: [0.3, 1.2, 2.6, 4.0] },
};
