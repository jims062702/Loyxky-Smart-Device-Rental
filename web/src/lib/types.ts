import type { Timestamp } from 'firebase/firestore';

/** Live status published by the rental phone itself (single writer). */
export type DeviceStatus = 'AVAILABLE' | 'ACTIVE' | 'PAUSED' | 'LOCKED';
export type LockReason = 'EXPIRED' | 'REMOTE' | null;

/** Admin → phone commands (devices/{id}/commands). */
export type CommandType =
  | 'START'
  | 'EXTEND'
  | 'PAUSE'
  | 'RESUME'
  | 'LOCK'
  | 'UNLOCK_END'
  | 'SILENCE'
  | 'TEST_ALARM';

/** The ONLY events ever written to Firestore (no per-second ticks). */
export type EventType =
  | 'SESSION_START'
  | 'SESSION_PAUSE'
  | 'SESSION_RESUME'
  | 'SESSION_EXTEND'
  | 'DEVICE_LOCK'
  | 'DEVICE_UNLOCK'
  | 'UTANG_PAYMENT'
  | 'TEST_MODE_RUN'
  /** Admin added paid (or utang) time to a renter's saved time, not on any phone yet. */
  | 'TIME_PURCHASE'
  /** A session ended with time left: the phone moved it back to the renter's saved time. */
  | 'TIME_SAVED';

export interface Device {
  id: string;
  label: string;
  email: string;
  model?: string;
  notes?: string;
  // --- live state (written by the phone) ---
  status: DeviceStatus;
  remainingSeconds: number;
  anchorAt: Timestamp | null;
  sessionId: string | null;
  renterId: string | null;
  renterName: string | null;
  isTestSession: boolean;
  alarmActive: boolean;
  lockReason: LockReason;
  lastAckCommandId?: string | null;
  lastSyncAt?: Timestamp | null;
  platform?: 'android' | 'web' | null;
  deviceOwner?: boolean;
  appVersion?: string | null;
  protections?: Record<string, boolean> | null;
  // --- per-phone Owner Unlock (requested by admin, configured ON the phone) ---
  unlockSetup?: UnlockSetup | null;
  /** One or more owner PINs; ANY of them unlocks the phone and signs the unit out. */
  unlockPins?: Record<string, UnlockPin> | null;
  // --- admin metadata ---
  lastCommand?: { id: string; type: CommandType; issuedAt: Timestamp | null } | null;
  createdAt?: Timestamp | null;
}

/**
 * Only PIN is possible on rental phones: Android fingerprint enrollment requires a
 * system screen lock, which would stop the renter from using the phone.
 */
export type UnlockMethod = 'PIN';

/** Most owner PINs one phone can hold (also enforced by firestore.rules). */
export const MAX_UNLOCK_PINS = 10;

export interface UnlockPin {
  label: string;
  salt: string;
  hash: string;
  createdAt?: Timestamp | null;
}

export interface UnlockSetup {
  method: UnlockMethod;
  status: 'REQUESTED' | 'CONFIGURED' | 'CANCELLED';
  /** Name of the PIN being added, e.g. "Owner" or "Staff - Ana". */
  label?: string;
  requestedAt?: Timestamp | null;
  configuredAt?: Timestamp | null;
}

export interface Renter {
  id: string;
  name: string;
  contact: string;
  idNotes: string;
  total_utang: number;
  /**
   * Paid time the renter has not used yet, in seconds. Starting a session moves all of it onto the phone;
   * ending a session moves what is left back here. Missing on renters made before this existed (= 0).
   */
  saved_seconds?: number;
  createdAt?: Timestamp | null;
  updatedAt?: Timestamp | null;
}

export interface Command {
  id: string;
  type: CommandType;
  issuedAt: Timestamp | null;
  issuedBy: string;
  processed: boolean;
  processedAt?: Timestamp | null;
  sessionId?: string;
  renterId?: string;
  renterName?: string;
  seconds?: number;
  addSeconds?: number;
  isTestSession?: boolean;
  /** UNLOCK_END: move the time left back to the renter's saved time (default true). */
  saveTime?: boolean;
}

export interface RentalEvent {
  id: string;
  type: EventType;
  at: Timestamp | null;
  dayKey: string;
  actor: 'admin' | 'device';
  deviceId: string;
  deviceLabel: string;
  renterId: string | null;
  renterName: string | null;
  sessionId: string | null;
  seconds: number;
  amount: number;
  paid: boolean;
  isTestSession: boolean;
  note?: string;
}

export interface Session {
  id: string;
  deviceId: string;
  deviceLabel: string;
  renterId: string | null;
  renterName: string | null;
  isTestSession: boolean;
  status: 'ACTIVE' | 'ENDED';
  startedAt: Timestamp | null;
  endedAt: Timestamp | null;
  /** Time bought for this session (start + extends). Saved time it used is in savedSecondsUsed. */
  purchasedSeconds: number;
  savedSecondsUsed?: number;
  /** Time left when it ended, moved back to the renter's saved time by the phone. */
  savedSecondsReturned?: number;
  amountTotal: number;
  amountPaid: number;
  amountUnpaid: number;
}

export interface GlobalSettings {
  masterPin: string;
  /** Removes a phone's anti-uninstall / anti-factory-reset protection (on the phone). Admins only. */
  protectionPassword?: string;
  ratePerHour: number;
  updatedAt?: Timestamp | null;
}
