/**
 * Local rental engine for Browser Unit Mode (iPhone / any browser, soft-lock).
 * Mirrors the Android native engine (RentalEngine.kt) so both behave the same:
 *   * the countdown runs 100% locally from monotonic deltas (performance.now()),
 *   * commands from Firestore are applied as pure state transitions,
 *   * nothing is written to Firestore per second.
 */
import type { Command, DeviceStatus, LockReason } from './types';

export interface UnitState {
  status: DeviceStatus;
  remainingMs: number;
  sessionId: string | null;
  renterId: string | null;
  renterName: string | null;
  isTestSession: boolean;
  alarmActive: boolean;
  lockReason: LockReason;
  remind10Fired: boolean;
  remind5Fired: boolean;
}

export type Effect = 'REMIND_10' | 'REMIND_5' | 'EXPIRED' | 'TEST_ALARM';

export const IDLE: UnitState = {
  status: 'AVAILABLE',
  remainingMs: 0,
  sessionId: null,
  renterId: null,
  renterName: null,
  isTestSession: false,
  alarmActive: false,
  lockReason: null,
  remind10Fired: true,
  remind5Fired: true,
};

export const REMIND_10_TEXT = '10 minutos na lang ang nabilin sa imong oras!';
export const REMIND_5_TEXT = '5 minutos na lang! Palihug pag-extend o i-uli na ang unit.';
export const ALARM_TEXT = 'Bayad, bayad, bayad, bayad!';

/** 10m / 5m reminders. Test sessions compress them to 30 s / 15 s so a 1-minute test exercises everything. */
export function thresholds(isTest: boolean) {
  return isTest ? { r10: 30_000, r5: 15_000 } : { r10: 600_000, r5: 300_000 };
}

type Cmd = Pick<Command, 'type' | 'seconds' | 'addSeconds' | 'sessionId' | 'renterId' | 'renterName' | 'isTestSession'>;

export function applyCommand(s: UnitState, c: Cmd): { state: UnitState; effects: Effect[] } {
  switch (c.type) {
    case 'START': {
      const isTest = Boolean(c.isTestSession);
      const remainingMs = Math.max(0, (c.seconds ?? 0) * 1000);
      const t = thresholds(isTest);
      return {
        state: {
          status: 'ACTIVE',
          remainingMs,
          sessionId: c.sessionId ?? null,
          renterId: c.renterId ?? null,
          renterName: c.renterName ?? null,
          isTestSession: isTest,
          alarmActive: false,
          lockReason: null,
          remind10Fired: remainingMs <= t.r10,
          remind5Fired: remainingMs <= t.r5,
        },
        effects: [],
      };
    }
    case 'EXTEND': {
      if (s.status === 'AVAILABLE') return { state: s, effects: [] };
      const remainingMs = Math.max(0, s.remainingMs) + Math.max(0, (c.addSeconds ?? 0) * 1000);
      const t = thresholds(s.isTestSession);
      return {
        state: {
          ...s,
          // LOCKED → ACTIVE is "Extend & Continue"; PAUSED stays paused.
          status: s.status === 'PAUSED' ? 'PAUSED' : 'ACTIVE',
          remainingMs,
          alarmActive: false,
          lockReason: null,
          remind10Fired: remainingMs <= t.r10 ? s.remind10Fired : false,
          remind5Fired: remainingMs <= t.r5 ? s.remind5Fired : false,
        },
        effects: [],
      };
    }
    case 'PAUSE':
      return { state: s.status === 'ACTIVE' ? { ...s, status: 'PAUSED' } : s, effects: [] };
    case 'RESUME':
      return { state: s.status === 'PAUSED' ? { ...s, status: 'ACTIVE' } : s, effects: [] };
    case 'LOCK':
      return { state: { ...s, status: 'LOCKED', lockReason: 'REMOTE', alarmActive: true }, effects: [] };
    case 'UNLOCK_END':
      return { state: { ...IDLE }, effects: [] };
    case 'SILENCE':
      return { state: { ...s, alarmActive: false }, effects: [] };
    case 'TEST_ALARM':
      return { state: s, effects: ['TEST_ALARM'] };
    default:
      return { state: s, effects: [] };
  }
}

/** Advance the countdown by a monotonic delta. */
export function tick(s: UnitState, deltaMs: number): { state: UnitState; effects: Effect[] } {
  if (s.status !== 'ACTIVE' || deltaMs <= 0) return { state: s, effects: [] };
  const remainingMs = Math.max(0, s.remainingMs - deltaMs);
  const t = thresholds(s.isTestSession);
  if (remainingMs <= 0) {
    return {
      state: {
        ...s,
        remainingMs: 0,
        status: 'LOCKED',
        lockReason: 'EXPIRED',
        alarmActive: true,
        remind10Fired: true,
        remind5Fired: true,
      },
      effects: ['EXPIRED'],
    };
  }
  if (!s.remind5Fired && remainingMs <= t.r5) {
    return { state: { ...s, remainingMs, remind5Fired: true, remind10Fired: true }, effects: ['REMIND_5'] };
  }
  if (!s.remind10Fired && remainingMs <= t.r10) {
    return { state: { ...s, remainingMs, remind10Fired: true }, effects: ['REMIND_10'] };
  }
  return { state: { ...s, remainingMs }, effects: [] };
}

// ---------------------------------------------------------------- persistence

const KEY = 'loyxky.unit.v1';

interface Persisted {
  state: UnitState;
  savedWallMs: number;
  appliedIds: string[];
}

export function loadUnit(): { state: UnitState; appliedIds: string[] } {
  try {
    const raw = localStorage.getItem(KEY);
    if (!raw) return { state: { ...IDLE }, appliedIds: [] };
    const p = JSON.parse(raw) as Persisted;
    // Page was closed: count the wall-clock gap, but never let a clock set BACKWARDS add time.
    const gap = Math.max(0, Date.now() - p.savedWallMs);
    const { state } = tick(p.state, gap);
    return { state, appliedIds: p.appliedIds ?? [] };
  } catch {
    return { state: { ...IDLE }, appliedIds: [] };
  }
}

export function saveUnit(state: UnitState, appliedIds: string[]) {
  const p: Persisted = { state, savedWallMs: Date.now(), appliedIds: appliedIds.slice(-100) };
  localStorage.setItem(KEY, JSON.stringify(p));
}
