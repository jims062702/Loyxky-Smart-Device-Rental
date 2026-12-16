/**
 * Admin-side Firestore actions. Every action is ONE batched write made of:
 *   1. a command for exactly one phone       devices/{id}/commands/{cmdId}
 *   2. the admin's view of what was asked    devices/{id}.lastCommand
 *   3. an event for the ledger/analytics     events/{eventId}
 *   4. billing side effects                  sessions/{sid}, renters/{rid}.total_utang
 * The phone applies the command locally and publishes its own state (single writer),
 * so a command issued while a phone is offline is simply delivered when it reconnects.
 */
import {
  collection,
  doc,
  getDoc,
  increment,
  serverTimestamp,
  setDoc,
  updateDoc,
  deleteDoc,
  deleteField,
  writeBatch,
  type WriteBatch,
} from 'firebase/firestore';
import type { User } from 'firebase/auth';
import { auth, checkDeviceCredentials, db, provisionDeviceAccount } from './firebase';
import { dayKey, formatDuration, priceFor, RATE_PER_HOUR, TEST_SESSION_SECONDS } from './pricing';
import { needsAttention } from './live';
import { hashPin, randomSalt } from './pin';
import { MAX_UNLOCK_PINS, type CommandType, type Device, type EventType, type Renter } from './types';

/** 'saved': sent now. 'queued': this browser is offline; Firestore keeps it and sends it when back online. */
export type CommitResult = 'saved' | 'queued';

// ---------------------------------------------------------------- instant saves
// Firestore applies a write to its local cache the moment it is made, so every screen (dashboard, renters,
// analytics…) shows the change at once. We never wait for the server's confirmation: the write goes out in the
// background (kept and retried while offline). If the server ever refuses it, Firestore undoes the local change
// and the listener below shows an error toast.

type WriteErrorListener = (label: string | null, error: Error) => void;
let onWriteError: WriteErrorListener = (label, e) => console.error('[LOYXKY] write failed', label, e);
let writeLabel: string | null = null;

/** The toast layer registers here, so a write the server refuses later still shows an error. */
export function setWriteErrorListener(fn: WriteErrorListener) {
  onWriteError = fn;
}

/** Runs an action with a name, so an error that comes back later can say which change failed. */
export async function withWriteLabel<T>(label: string, fn: () => Promise<T>): Promise<T> {
  writeLabel = label;
  try {
    return await fn();
  } finally {
    writeLabel = null;
  }
}

/** Sends a server write in the background; reports a later refusal instead of waiting for it. */
function inBackground(write: Promise<unknown>) {
  const label = writeLabel;
  write.catch((e) => onWriteError(label, e as Error));
}

/** Applies the batch at once (local cache → every screen) and returns without waiting for the server. */
function commitNow(b: WriteBatch): CommitResult {
  inBackground(b.commit());
  return navigator.onLine ? 'saved' : 'queued';
}

function uid(): string {
  const u = auth.currentUser;
  if (!u) throw new Error('Not signed in');
  return u.uid;
}

function addCommand(
  b: WriteBatch,
  device: Device,
  type: CommandType,
  payload: Record<string, unknown> = {},
): string {
  const ref = doc(collection(db, 'devices', device.id, 'commands'));
  b.set(ref, {
    id: ref.id,
    type,
    ...payload,
    issuedAt: serverTimestamp(),
    issuedBy: uid(),
    processed: false,
  });
  b.update(doc(db, 'devices', device.id), {
    lastCommand: { id: ref.id, type, issuedAt: serverTimestamp() },
  });
  return ref.id;
}

interface EventInput {
  type: EventType;
  device?: Device | null;
  renterId?: string | null;
  renterName?: string | null;
  sessionId?: string | null;
  seconds?: number;
  amount?: number;
  paid?: boolean;
  isTestSession?: boolean;
  note?: string;
}

function addEvent(b: WriteBatch, e: EventInput) {
  const ref = doc(collection(db, 'events'));
  const d = e.device ?? null;
  b.set(ref, {
    id: ref.id,
    type: e.type,
    at: serverTimestamp(),
    dayKey: dayKey(),
    actor: 'admin',
    deviceId: d?.id ?? '',
    deviceLabel: d?.label ?? '',
    renterId: e.renterId ?? d?.renterId ?? null,
    renterName: e.renterName ?? d?.renterName ?? null,
    sessionId: e.sessionId ?? d?.sessionId ?? null,
    seconds: e.seconds ?? 0,
    amount: e.amount ?? 0,
    paid: e.paid ?? true,
    isTestSession: e.isTestSession ?? d?.isTestSession ?? false,
    note: e.note ?? null,
  });
}

// ---------------------------------------------------------------- sessions

/** Walk-in renters have no renter record: they pay upfront (no utang) and have no saved time. */
export const WALK_IN_NAME = 'Walk-in';

/** A renter's saved time in seconds (paid time not on any phone right now). */
export const savedSecondsOf = (r: Renter | null | undefined) => Math.max(0, Math.floor(r?.saved_seconds ?? 0));

/** The phone this renter is using right now (not a test), if any. Their time is on that phone. */
export const phoneOfRenter = (devices: Device[], renterId: string) =>
  devices.find((d) => d.renterId === renterId && d.status !== 'AVAILABLE' && !d.isTestSession) ?? null;

/**
 * Starts a rental. A renter's whole saved time goes onto the phone, plus [addSeconds] bought now
 * (paid, or added to their utang). Only the time bought now is charged. Walk-ins must buy time.
 */
export async function startSession(
  device: Device,
  renter: Renter | null,
  addSeconds: number,
  paid: boolean,
): Promise<CommitResult> {
  const saved = savedSecondsOf(renter);
  const seconds = saved + Math.max(0, addSeconds);
  if (seconds <= 0) {
    throw new Error(renter ? `${renter.name} has no saved time. Add time to start.` : 'Choose how long to rent.');
  }
  const amount = priceFor(addSeconds);
  if (!renter || amount === 0) paid = true; // utang needs a renter and something to charge
  const renterId = renter?.id ?? null;
  const renterName = renter?.name ?? WALK_IN_NAME;
  const b = writeBatch(db);
  const sRef = doc(collection(db, 'sessions'));
  b.set(sRef, {
    id: sRef.id,
    deviceId: device.id,
    deviceLabel: device.label,
    renterId,
    renterName,
    isTestSession: false,
    status: 'ACTIVE',
    startedAt: serverTimestamp(),
    endedAt: null,
    purchasedSeconds: addSeconds,
    savedSecondsUsed: saved,
    amountTotal: amount,
    amountPaid: paid ? amount : 0,
    amountUnpaid: paid ? 0 : amount,
    createdBy: uid(),
    updatedAt: serverTimestamp(),
  });
  addCommand(b, device, 'START', {
    sessionId: sRef.id,
    renterId,
    renterName,
    seconds,
    isTestSession: false,
  });
  // `seconds` on the event is time SOLD now (analytics counts it once); saved time was sold earlier.
  addEvent(b, {
    type: 'SESSION_START',
    device,
    renterId,
    renterName,
    sessionId: sRef.id,
    seconds: addSeconds,
    amount,
    paid,
    isTestSession: false,
    note: saved > 0 ? `Used ${formatDuration(saved)} saved time` : undefined,
  });
  if (renter && (saved > 0 || (!paid && amount > 0))) {
    b.update(doc(db, 'renters', renter.id), {
      ...(saved > 0 ? { saved_seconds: increment(-saved) } : {}),
      ...(!paid && amount > 0 ? { total_utang: increment(amount) } : {}),
      updatedAt: serverTimestamp(),
    });
  }
  return commitNow(b);
}

/**
 * Adds time to a renter, paid or as utang. If they are using a phone right now the time goes
 * straight onto it (an extend; from "time's up" it also unlocks). Otherwise it is saved for next time.
 */
export async function addRenterTime(
  renter: Renter,
  seconds: number,
  paid: boolean,
  phone: Device | null,
): Promise<CommitResult> {
  if (seconds < 60) throw new Error('Add at least 1 minute.');
  if (phone) return extendSession(phone, seconds, paid, needsAttention(phone, Date.now()));
  const amount = priceFor(seconds);
  const b = writeBatch(db);
  b.update(doc(db, 'renters', renter.id), {
    saved_seconds: increment(seconds),
    ...(!paid && amount > 0 ? { total_utang: increment(amount) } : {}),
    updatedAt: serverTimestamp(),
  });
  addEvent(b, {
    type: 'TIME_PURCHASE',
    device: null,
    renterId: renter.id,
    renterName: renter.name,
    sessionId: null,
    seconds,
    amount,
    paid: paid || amount === 0,
    isTestSession: false,
    note: 'Added to saved time',
  });
  return commitNow(b);
}

/** "Test Unit - 1 Min": 60 s, ₱0.00, excluded from revenue & utang analytics. */
export async function startTestSession(device: Device): Promise<CommitResult> {
  const b = writeBatch(db);
  const sRef = doc(collection(db, 'sessions'));
  b.set(sRef, {
    id: sRef.id,
    deviceId: device.id,
    deviceLabel: device.label,
    renterId: null,
    renterName: 'Owner Test',
    isTestSession: true,
    status: 'ACTIVE',
    startedAt: serverTimestamp(),
    endedAt: null,
    purchasedSeconds: TEST_SESSION_SECONDS,
    amountTotal: 0,
    amountPaid: 0,
    amountUnpaid: 0,
    createdBy: uid(),
    updatedAt: serverTimestamp(),
  });
  addCommand(b, device, 'START', {
    sessionId: sRef.id,
    renterId: null,
    renterName: 'Owner Test',
    seconds: TEST_SESSION_SECONDS,
    isTestSession: true,
  });
  addEvent(b, {
    type: 'TEST_MODE_RUN',
    device,
    renterId: null,
    renterName: 'Owner Test',
    sessionId: sRef.id,
    seconds: TEST_SESSION_SECONDS,
    amount: 0,
    paid: true,
    isTestSession: true,
  });
  return commitNow(b);
}

export async function pauseSession(device: Device) {
  const b = writeBatch(db);
  addCommand(b, device, 'PAUSE');
  addEvent(b, { type: 'SESSION_PAUSE', device });
  return commitNow(b);
}

export async function resumeSession(device: Device) {
  const b = writeBatch(db);
  addCommand(b, device, 'RESUME');
  addEvent(b, { type: 'SESSION_RESUME', device });
  return commitNow(b);
}

/**
 * Extend time. Works while ACTIVE / PAUSED, and from LOCKED it is
 * "Extend & Continue": the phone unlocks and keeps the same renter session.
 */
export async function extendSession(
  device: Device,
  addSeconds: number,
  paid: boolean,
  wasLocked: boolean,
): Promise<CommitResult> {
  const amount = device.isTestSession ? 0 : priceFor(addSeconds);
  const b = writeBatch(db);
  addCommand(b, device, 'EXTEND', { addSeconds });
  addEvent(b, {
    type: 'SESSION_EXTEND',
    device,
    seconds: addSeconds,
    amount,
    paid: paid || amount === 0,
    note: wasLocked ? 'Extend & Continue' : undefined,
  });
  if (wasLocked) addEvent(b, { type: 'DEVICE_UNLOCK', device, note: 'Extend & Continue' });
  if (device.sessionId) {
    b.update(doc(db, 'sessions', device.sessionId), {
      purchasedSeconds: increment(addSeconds),
      amountTotal: increment(amount),
      amountPaid: increment(paid ? amount : 0),
      amountUnpaid: increment(paid ? 0 : amount),
      updatedAt: serverTimestamp(),
    });
  }
  if (!paid && amount > 0 && device.renterId) {
    b.update(doc(db, 'renters', device.renterId), {
      total_utang: increment(amount),
      updatedAt: serverTimestamp(),
    });
  }
  return commitNow(b);
}

/** Remote lock: phone locks immediately and starts the max-volume "Bayad!" alarm. */
export async function remoteLock(device: Device) {
  const b = writeBatch(db);
  addCommand(b, device, 'LOCK');
  addEvent(b, { type: 'DEVICE_LOCK', device, note: 'Remote lock' });
  return commitNow(b);
}

/**
 * "End session": no extra time, the phone locks until the next rental. With [saveTime] the phone moves the
 * time left back to the renter's saved time when it applies this (it runs the clock, so its number is exact,
 * also if it is offline now).
 */
export async function unlockOnly(device: Device, saveTime = true) {
  const b = writeBatch(db);
  addCommand(b, device, 'UNLOCK_END', { saveTime });
  addEvent(b, { type: 'DEVICE_UNLOCK', device, note: saveTime ? 'End session' : 'End session (time not saved)' });
  if (device.sessionId) {
    b.update(doc(db, 'sessions', device.sessionId), {
      status: 'ENDED',
      endedAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    });
  }
  return commitNow(b);
}

export async function silenceAlarm(device: Device) {
  const b = writeBatch(db);
  addCommand(b, device, 'SILENCE');
  return commitNow(b);
}

/** Plays the real alarm path on the phone for ~5 s (max volume + Bisaya voice). */
export async function testAlarmOnDevice(device: Device) {
  const b = writeBatch(db);
  addCommand(b, device, 'TEST_ALARM');
  return commitNow(b);
}

// ---------------------------------------------------------------- renters

export async function createRenter(data: { name: string; contact: string; idNotes: string }) {
  const ref = doc(collection(db, 'renters'));
  inBackground(setDoc(ref, {
    id: ref.id,
    name: data.name.trim(),
    contact: data.contact.trim(),
    idNotes: data.idNotes.trim(),
    total_utang: 0,
    saved_seconds: 0,
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  }));
  return ref.id;
}

export async function updateRenter(id: string, data: Partial<Pick<Renter, 'name' | 'contact' | 'idNotes'>>) {
  inBackground(updateDoc(doc(db, 'renters', id), { ...data, updatedAt: serverTimestamp() }));
}

export async function deleteRenter(id: string) {
  inBackground(deleteDoc(doc(db, 'renters', id)));
}

/** "Pay Utang": reduces the running balance and logs UTANG_PAYMENT (counted as cash). */
export async function payUtang(renter: Renter, amount: number): Promise<CommitResult> {
  const amt = Math.min(Math.max(0, Math.round(amount * 100) / 100), renter.total_utang);
  if (amt <= 0) throw new Error('Nothing to pay');
  const b = writeBatch(db);
  b.update(doc(db, 'renters', renter.id), {
    total_utang: increment(-amt),
    updatedAt: serverTimestamp(),
  });
  addEvent(b, {
    type: 'UTANG_PAYMENT',
    device: null,
    renterId: renter.id,
    renterName: renter.name,
    sessionId: null,
    amount: amt,
    paid: true,
    isTestSession: false,
  });
  return commitNow(b);
}

// ---------------------------------------------------------------- devices

/**
 * Provision a rental phone: creates its Firebase Auth account through the
 * SecondaryWorker app (admin stays signed in), then its device document.
 * deviceId === the phone account's uid, so each phone listens ONLY to itself.
 */
export async function provisionDevice(input: {
  label: string;
  email: string;
  password: string;
  model: string;
}) {
  // Creating the sign-in account needs the server (Firebase Auth); the documents after it do not wait.
  const deviceUid = await provisionDeviceAccount(input.email.trim(), input.password);
  const b = writeBatch(db);
  b.set(doc(db, 'devices', deviceUid), {
    id: deviceUid,
    label: input.label.trim(),
    email: input.email.trim().toLowerCase(),
    model: input.model.trim(),
    notes: '',
    status: 'AVAILABLE',
    remainingSeconds: 0,
    anchorAt: null,
    sessionId: null,
    renterId: null,
    renterName: null,
    isTestSession: false,
    alarmActive: false,
    lockReason: null,
    lastAckCommandId: null,
    lastCommand: null,
    lastSyncAt: null,
    platform: null,
    deviceOwner: false,
    appVersion: null,
    protections: null,
    createdAt: serverTimestamp(),
    createdBy: uid(),
  });
  // Kept for the sign-in QR (admins only).
  b.set(doc(db, 'deviceLogins', deviceUid), {
    email: input.email.trim().toLowerCase(),
    password: input.password,
    updatedAt: serverTimestamp(),
  });
  commitNow(b);
  return deviceUid;
}

export async function updateDeviceMeta(id: string, data: { label?: string; model?: string; notes?: string }) {
  inBackground(updateDoc(doc(db, 'devices', id), data));
}

export async function deleteDevice(id: string) {
  const b = writeBatch(db);
  b.delete(doc(db, 'devices', id));
  b.delete(doc(db, 'deviceLogins', id));
  b.delete(doc(db, 'deviceSecrets', id));
  return commitNow(b);
}

// ---------------------------------------------------------------- QR sign-in for rental phones

export interface DeviceLogin {
  email: string;
  password: string;
}

/** Text inside the sign-in QR code. The LOYXKY app on the phone reads it and signs in. */
export const loginQrPayload = (l: DeviceLogin) => JSON.stringify({ app: 'loyxky', v: 1, email: l.email, password: l.password });

/** A phone's sign-in details, kept so the QR can be shown again (admins only, see firestore.rules). */
export async function fetchDeviceLogin(deviceId: string): Promise<DeviceLogin | null> {
  const snap = await getDoc(doc(db, 'deviceLogins', deviceId));
  if (!snap.exists()) return null;
  const d = snap.data();
  return typeof d.email === 'string' && typeof d.password === 'string' ? { email: d.email, password: d.password } : null;
}

/** For phones added before QR sign-in: checks the password is right, then keeps it for the QR. */
export async function saveDeviceLogin(device: Device, password: string): Promise<DeviceLogin> {
  let uid: string;
  try {
    uid = await checkDeviceCredentials(device.email, password);
  } catch {
    throw new Error("That password doesn't match this phone's account.");
  }
  if (uid !== device.id) throw new Error('That account belongs to a different phone.');
  const login = { email: device.email, password };
  inBackground(setDoc(doc(db, 'deviceLogins', device.id), { ...login, updatedAt: serverTimestamp() }));
  return login;
}

/**
 * "Setup Owner Unlock": asks THAT phone (signed in with its unit account) to show the
 * "Setup Owner Unlock PIN" screen. The owner types the PIN on the phone itself; from then
 * on that PIN unlocks it (offline) and is required to sign the unit account out.
 */
export const unlockPinCount = (d: Device) => Object.keys(d.unlockPins ?? {}).length;

/** Asks THAT phone to show "Add Owner PIN" (named [label]). Only while the unit is Available. */
export async function requestUnlockSetup(device: Device, label: string) {
  if (device.status !== 'AVAILABLE') throw new Error('Add owner PINs while the unit is Available (not rented).');
  if (unlockPinCount(device) >= MAX_UNLOCK_PINS) throw new Error(`A unit can hold at most ${MAX_UNLOCK_PINS} PINs.`);
  inBackground(
    updateDoc(doc(db, 'devices', device.id), {
      unlockSetup: { method: 'PIN', status: 'REQUESTED', label: label.trim() || 'Owner', requestedAt: serverTimestamp(), configuredAt: null },
    }),
  );
}

export async function cancelUnlockSetupRequest(device: Device) {
  inBackground(
    updateDoc(doc(db, 'devices', device.id), {
      'unlockSetup.status': unlockPinCount(device) > 0 ? 'CONFIGURED' : 'CANCELLED',
    }),
  );
}

/** Removes one owner PIN from a unit (hash on the device doc + plain copy). */
export async function removeUnlockPin(device: Device, pinId: string) {
  const b = writeBatch(db);
  b.update(doc(db, 'devices', device.id), { [`unlockPins.${pinId}`]: deleteField() });
  b.set(doc(db, 'deviceSecrets', device.id), { pins: { [pinId]: deleteField() } }, { merge: true });
  return commitNow(b);
}

/** The unit's plain-text owner PINs by id (admins only, see deviceSecrets rules). */
export async function fetchDevicePins(deviceId: string): Promise<Record<string, string>> {
  const snap = await getDoc(doc(db, 'deviceSecrets', deviceId));
  const pins = (snap.exists() ? snap.data().pins : null) as Record<string, { pin?: string }> | null;
  return Object.fromEntries(Object.entries(pins ?? {}).map(([id, v]) => [id, v?.pin ?? '']));
}

// ---------------------------------------------------------------- settings / owner

/** Saves the visible master PIN (admins only) and its salted hash (phones, offline unlock). */
export async function saveMasterPin(pin: string) {
  const salt = randomSalt();
  const hash = await hashPin(pin, salt);
  const b = writeBatch(db);
  b.set(
    doc(db, 'settings', 'global'),
    { masterPin: pin, ratePerHour: RATE_PER_HOUR, updatedAt: serverTimestamp() },
    { merge: true },
  );
  b.set(doc(db, 'settings', 'devicePin'), { salt, hash, updatedAt: serverTimestamp() });
  return commitNow(b);
}

/**
 * Protection password: the only way to remove LOYXKY's anti-uninstall / anti-factory-reset
 * protection on a rental phone (Owner → Remove protection). Visible to admins; phones get a salted hash.
 */
export async function saveProtectionPassword(password: string) {
  const salt = randomSalt();
  const hash = await hashPin(password, salt);
  const b = writeBatch(db);
  b.set(doc(db, 'settings', 'global'), { protectionPassword: password, updatedAt: serverTimestamp() }, { merge: true });
  b.set(doc(db, 'settings', 'protection'), { salt, hash, updatedAt: serverTimestamp() });
  return commitNow(b);
}

/** First run: the very first account becomes the owner (enforced by security rules). */
export async function claimOwner(user: User) {
  const b = writeBatch(db);
  b.set(doc(db, 'admins', user.uid), {
    uid: user.uid,
    email: user.email,
    role: 'owner',
    createdAt: serverTimestamp(),
  });
  b.set(doc(db, 'meta', 'owner'), { uid: user.uid, createdAt: serverTimestamp() });
  await b.commit();
  const settings = await getDoc(doc(db, 'settings', 'global'));
  if (!settings.exists()) await saveMasterPin('1234');
}
