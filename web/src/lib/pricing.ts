/** ₱10.00 = 1 hour. Shared by every price calculation in the app. */
export const RATE_PER_HOUR = 10;
export const TEST_SESSION_SECONDS = 60;

export const DURATION_PRESETS: { label: string; seconds: number }[] = [
  { label: '30m', seconds: 30 * 60 },
  { label: '1h', seconds: 3600 },
  { label: '2h', seconds: 2 * 3600 },
  { label: '3h', seconds: 3 * 3600 },
  { label: '5h', seconds: 5 * 3600 },
  { label: '12h', seconds: 12 * 3600 },
];

export const EXTEND_PRESETS: { label: string; seconds: number }[] = [
  { label: '+15m', seconds: 15 * 60 },
  { label: '+30m', seconds: 30 * 60 },
  { label: '+1h', seconds: 3600 },
  { label: '+2h', seconds: 2 * 3600 },
  { label: '+3h', seconds: 3 * 3600 },
];

const round2 = (n: number) => Math.round(n * 100) / 100;

/** Cost of a duration at ₱10/hr, pro-rated to the minute (e.g. 30m = ₱5.00, 45m = ₱7.50). */
export function priceFor(seconds: number, ratePerHour = RATE_PER_HOUR): number {
  const minutes = Math.ceil(Math.max(0, seconds) / 60);
  return round2((minutes / 60) * ratePerHour);
}

const peso = new Intl.NumberFormat('en-PH', {
  style: 'currency',
  currency: 'PHP',
  minimumFractionDigits: 2,
});
export const formatPeso = (n: number) => peso.format(n || 0);

/** 5025 → "01:23:45"; under an hour in test mode → "00:45". */
export function formatClock(totalSeconds: number, compact = false): string {
  const s = Math.max(0, Math.floor(totalSeconds));
  const h = Math.floor(s / 3600);
  const m = Math.floor((s % 3600) / 60);
  const sec = s % 60;
  const pad = (v: number) => String(v).padStart(2, '0');
  if (compact && h === 0) return `${pad(m)}:${pad(sec)}`;
  return `${pad(h)}:${pad(m)}:${pad(sec)}`;
}

/** 5400 → "1h 30m". */
export function formatDuration(seconds: number): string {
  const s = Math.max(0, Math.round(seconds));
  const h = Math.floor(s / 3600);
  const m = Math.round((s % 3600) / 60);
  if (h && m) return `${h}h ${m}m`;
  if (h) return `${h}h`;
  if (m) return `${m}m`;
  return `${s}s`;
}

/** Local calendar day key used for analytics grouping, e.g. "2026-12-15". */
export function dayKey(d = new Date()): string {
  const y = d.getFullYear();
  const m = String(d.getMonth() + 1).padStart(2, '0');
  const day = String(d.getDate()).padStart(2, '0');
  return `${y}-${m}-${day}`;
}
