/**
 * Device-side Firestore writes (Browser Unit Mode). Same contract as the Android
 * app's DeviceSync (mobile/lib/device/device_sync.dart):
 *   - the phone is the single writer of its live state,
 *   - writes happen ONLY on discrete events (command applied, expiry lock,
 *     owner unlock/extend, reconnect refresh); never per second,
 *   - every write is fire-and-forget so it queues offline and syncs later.
 */
import { collection, doc, getDoc, increment, serverTimestamp, writeBatch, type WriteBatch } from 'firebase/firestore';
import { db } from './firebase';
import { dayKey, priceFor } from './pricing';
import { hashPin, randomSalt } from './pin';
import type { UnitState } from './engine';
import type { EventType, UnlockPin } from './types';

export const APP_VERSION = '1.0.0-web';

export interface DeviceMeta {
  id: string;
  label: string;
}

function stateFields(s: UnitState, ackId?: string) {
  return {
    status: s.status,
    remainingSeconds: Math.ceil(Math.max(0, s.remainingMs) / 1000),
    anchorAt: serverTimestamp(),
    sessionId: s.sessionId,
    renterId: s.renterId,
    renterName: s.renterName,
    isTestSession: s.isTestSession,
    alarmActive: s.alarmActive,
    lockReason: s.lockReason,
    lastSyncAt: serverTimestamp(),
    platform: 'web',
    deviceOwner: false,
    appVersion: APP_VERSION,
    ...(ackId ? { lastAckCommandId: ackId } : {}),
  };
}

function addEvent(
  b: WriteBatch,
  d: DeviceMeta,
  s: UnitState,
  type: EventType,
  extra: { seconds?: number; amount?: number; paid?: boolean; note?: string } = {},
) {
  const ref = doc(collection(db, 'events'));
  b.set(ref, {
    id: ref.id,
    type,
    at: serverTimestamp(),
    dayKey: dayKey(),
    actor: 'device',
    deviceId: d.id,
    deviceLabel: d.label,
    renterId: s.renterId,
    renterName: s.renterName,
    sessionId: s.sessionId,
    seconds: extra.seconds ?? 0,
    amount: extra.amount ?? 0,
    paid: extra.paid ?? true,
    isTestSession: s.isTestSession,
    note: extra.note ?? null,
  });
}

const fire = (b: WriteBatch) => b.commit().catch((e) => console.error('[LOYXKY] device write failed', e));

export function publishState(d: DeviceMeta, s: UnitState) {
  const b = writeBatch(db);
  b.update(doc(db, 'devices', d.id), stateFields(s));
  fire(b);
}

export function ackCommand(d: DeviceMeta, cmdId: string, s: UnitState, result = 'applied') {
  const b = writeBatch(db);
  b.update(doc(db, 'devices', d.id, 'commands', cmdId), { processed: true, processedAt: serverTimestamp(), result });
  b.update(doc(db, 'devices', d.id), stateFields(s, cmdId));
  fire(b);
}

// ---------------------------------------------------------------- renter saved time

/** Time left that goes back to the renter's saved time when a session ends (renters only, never tests). */
export function leftoverToSave(before: UnitState): number {
  if (!before.renterId || before.isTestSession || before.status === 'AVAILABLE') return 0;
  return Math.ceil(Math.max(0, before.remainingMs) / 1000);
}

/**
 * Moves [seconds] back to the renter's saved time. Must share a batch with the state write that ends the
 * session: the rules check it against the time this unit last reported, while the renter is still on it.
 */
function returnSavedTime(b: WriteBatch, d: DeviceMeta, before: UnitState, seconds: number) {
  if (seconds <= 0 || !before.renterId) return;
  b.update(doc(db, 'renters', before.renterId), { saved_seconds: increment(seconds), updatedAt: serverTimestamp() });
  addEvent(b, d, before, 'TIME_SAVED', { seconds, note: 'Time left saved for the next rental' });
  if (before.sessionId) {
    b.update(doc(db, 'sessions', before.sessionId), { savedSecondsReturned: seconds, updatedAt: serverTimestamp() });
  }
}

/** Admin "End session" applied here: ack + new state, and the renter keeps the time that was left. */
export function ackEndSession(d: DeviceMeta, cmdId: string, before: UnitState, after: UnitState, saveTime: boolean) {
  const b = writeBatch(db);
  b.update(doc(db, 'devices', d.id, 'commands', cmdId), { processed: true, processedAt: serverTimestamp(), result: 'applied' });
  b.update(doc(db, 'devices', d.id), stateFields(after, cmdId));
  if (saveTime) returnSavedTime(b, d, before, leftoverToSave(before));
  fire(b);
}

/** 00:00:00 reached locally (works offline; synced when back online). */
export function reportExpired(d: DeviceMeta, s: UnitState) {
  const b = writeBatch(db);
  b.update(doc(db, 'devices', d.id), stateFields(s));
  addEvent(b, d, s, 'DEVICE_LOCK', { note: 'Time up (auto-lock)' });
  if (s.sessionId) b.update(doc(db, 'sessions', s.sessionId), { lockedAt: serverTimestamp(), updatedAt: serverTimestamp() });
  fire(b);
}

/** Owner "Extend & Continue" (or plain extend) entered on the unit with the master PIN. */
export function reportOwnerExtend(d: DeviceMeta, before: UnitState, after: UnitState, seconds: number, paid: boolean) {
  const amount = before.isTestSession ? 0 : priceFor(seconds);
  const wasLocked = before.status === 'LOCKED';
  const b = writeBatch(db);
  b.update(doc(db, 'devices', d.id), stateFields(after));
  addEvent(b, d, after, 'SESSION_EXTEND', { seconds, amount, paid: paid || amount === 0, note: 'On-device owner extend' });
  if (wasLocked) addEvent(b, d, after, 'DEVICE_UNLOCK', { note: 'Extend & Continue (on-device PIN)' });
  if (after.sessionId) {
    b.update(doc(db, 'sessions', after.sessionId), {
      purchasedSeconds: increment(seconds),
      amountTotal: increment(amount),
      amountPaid: increment(paid ? amount : 0),
      amountUnpaid: increment(paid ? 0 : amount),
      updatedAt: serverTimestamp(),
    });
  }
  if (!paid && amount > 0 && after.renterId) {
    b.update(doc(db, 'renters', after.renterId), { total_utang: increment(amount), updatedAt: serverTimestamp() });
  }
  fire(b);
}

/** Owner "End session" on the unit: the renter keeps the time that was left. */
export function reportOwnerUnlockOnly(d: DeviceMeta, before: UnitState, after: UnitState) {
  const b = writeBatch(db);
  b.update(doc(db, 'devices', d.id), stateFields(after));
  addEvent(b, d, before, 'DEVICE_UNLOCK', { note: 'End session (on-device PIN)' });
  if (before.sessionId) {
    b.update(doc(db, 'sessions', before.sessionId), { status: 'ENDED', endedAt: serverTimestamp(), updatedAt: serverTimestamp() });
  }
  returnSavedTime(b, d, before, leftoverToSave(before));
  fire(b);
}

/** Owner pause on the unit itself: works with no internet (synced later). */
export function reportOwnerPause(d: DeviceMeta, after: UnitState) {
  const b = writeBatch(db);
  b.update(doc(db, 'devices', d.id), stateFields(after));
  addEvent(b, d, after, 'SESSION_PAUSE', { note: 'On-device owner pause' });
  fire(b);
}

export function reportOwnerResume(d: DeviceMeta, after: UnitState) {
  const b = writeBatch(db);
  b.update(doc(db, 'devices', d.id), stateFields(after));
  addEvent(b, d, after, 'SESSION_RESUME', { note: 'On-device owner resume' });
  fire(b);
}

// ---------------------------------------------------------------- offline owner PINs
// 1) This unit's own Owner Unlock PIN (set up on the unit after the admin requests it).
// 2) The global master PIN (backup that works on every unit).
// Both are cached as salted SHA-256 hashes, so unlocking works with no internet.

const MASTER_KEY = 'loyxky.devicePin';
const UNIT_KEY = 'loyxky.unitPins';

type Hashed = { salt: string; hash: string };

const read = (k: string): Hashed | null => {
  try {
    const raw = localStorage.getItem(k);
    return raw ? (JSON.parse(raw) as Hashed) : null;
  } catch {
    return null;
  }
};

/** Refresh the cached master-PIN hash whenever Firestore (or its cache) is reachable. */
export async function refreshPinCache() {
  try {
    const snap = await getDoc(doc(db, 'settings', 'devicePin'));
    if (snap.exists()) localStorage.setItem(MASTER_KEY, JSON.stringify(snap.data()));
  } catch {
    /* offline: keep previous cache */
  }
}

const readUnitPins = (): Hashed[] => {
  try {
    const raw = localStorage.getItem(UNIT_KEY);
    const v = raw ? (JSON.parse(raw) as unknown) : [];
    return Array.isArray(v) ? (v as Hashed[]) : [];
  } catch {
    return [];
  }
};

/**
 * Mirrors this unit's owner PINs (salt + hash only) from the device doc, so they
 * work offline. An empty list only clears the cache when it came from the server,
 * so a stale local snapshot can never wipe the PINs.
 */
export function cacheUnitPins(pins: Record<string, UnlockPin> | null | undefined, fromServer: boolean) {
  const list = Object.values(pins ?? {})
    .filter((p) => p?.salt && p?.hash)
    .map((p) => ({ salt: p.salt, hash: p.hash }));
  if (list.length > 0) localStorage.setItem(UNIT_KEY, JSON.stringify(list));
  else if (fromServer) localStorage.removeItem(UNIT_KEY);
}

export const clearUnitPins = () => localStorage.removeItem(UNIT_KEY);
export const hasUnitPin = () => readUnitPins().length > 0;
export const hasPinCache = () => hasUnitPin() || Boolean(read(MASTER_KEY));

/** True if [pin] is ANY of this unit's owner PINs, or the master PIN. */
export async function verifyPin(pin: string): Promise<boolean> {
  const master = read(MASTER_KEY);
  for (const h of [...readUnitPins(), ...(master ? [master] : [])]) {
    if (h.salt && (await hashPin(pin, h.salt)) === h.hash) return true;
  }
  return false;
}

/**
 * Adds one owner PIN typed on this unit (the unit may hold several, e.g. owner +
 * staff). Device doc gets salt + hash; the plain copy goes to deviceSecrets,
 * which only admins can read.
 */
export async function addUnitPin(d: DeviceMeta, pin: string, label: string) {
  const id = randomSalt(6);
  const salt = randomSalt();
  const hash = await hashPin(pin, salt);
  localStorage.setItem(UNIT_KEY, JSON.stringify([...readUnitPins(), { salt, hash }]));
  const b = writeBatch(db);
  b.update(doc(db, 'devices', d.id), {
    'unlockSetup.status': 'CONFIGURED',
    'unlockSetup.configuredAt': serverTimestamp(),
    [`unlockPins.${id}`]: { label, salt, hash, createdAt: serverTimestamp() },
  });
  b.set(
    doc(db, 'deviceSecrets', d.id),
    { deviceId: d.id, pins: { [id]: { label, pin, updatedAt: serverTimestamp() } } },
    { merge: true },
  );
  fire(b);
}

export function cancelUnitPinSetup(d: DeviceMeta) {
  const b = writeBatch(db);
  b.update(doc(db, 'devices', d.id), { 'unlockSetup.status': hasUnitPin() ? 'CONFIGURED' : 'CANCELLED' });
  fire(b);
}
