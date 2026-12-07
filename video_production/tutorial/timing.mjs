// حساب مدة كل مشهد من قاعدة القراءة، ومزامنتها مع نبض الموسيقى.
export const BPM = 80;
export const BEAT = 60 / BPM; // 0.75 ث
export const MIN = 8;
export const MAX = 15;

const AR_DIGITS = '٠١٢٣٤٥٦٧٨٩';
export const arNum = (n) => String(n).replace(/\d/g, (d) => AR_DIGITS[d]);
export const stepLabel = (s) => (s ? `خطوة ${arNum(s[0])} من ${arNum(s[1])}` : '');

export const countWords = (text) =>
  (text || '')
    .replace(/[«»"“”،,.:؛!؟?()\[\]—–]/g, ' ')
    .split(/\s+/)
    .filter((w) => w && w !== '-' && w !== '•').length;

const snapUp = (t) => Math.ceil(t / BEAT - 1e-9) * BEAT;

export function timeScene(sc) {
  const words = countWords(sc.title) + countWords(sc.body) + countWords(stepLabel(sc.step));
  const read = words / 3 + 2;
  let dur;
  if (sc.fixed) dur = sc.minDur;
  else dur = Math.min(MAX, snapUp(Math.max(MIN, read, sc.minDur || 0)));
  return { words, read, dur, tooLong: !sc.fixed && read > MAX };
}

export function timeline(scenes) {
  let t = 0;
  return scenes.map((sc) => {
    const r = timeScene(sc);
    const row = { ...sc, ...r, start: t, end: t + r.dur };
    t += r.dur;
    return row;
  });
}

export const fmt = (s) => {
  const m = Math.floor(s / 60);
  const sec = s - m * 60;
  return `${m}:${sec.toFixed(sec % 1 ? 2 : 0).padStart(sec % 1 ? 5 : 2, '0')}`;
};
