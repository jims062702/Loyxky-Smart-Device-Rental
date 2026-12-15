import type { Device } from './types';

/**
 * Remaining seconds for display on the admin side. The phone only publishes
 * `remainingSeconds` + server `anchorAt` on discrete events; everyone else
 * extrapolates locally. Nothing is ever written per second.
 */
export function liveRemaining(d: Device, nowMs: number): number {
  const base = Math.max(0, d.remainingSeconds ?? 0);
  if (d.status !== 'ACTIVE' || !d.anchorAt) return base;
  const elapsed = Math.floor((nowMs - d.anchorAt.toMillis()) / 1000);
  return Math.max(0, base - Math.max(0, elapsed));
}

/** Locked, or ACTIVE but already at 00:00 (phone offline — it has locked itself locally). */
export function needsAttention(d: Device, nowMs: number): boolean {
  if (d.status === 'LOCKED') return true;
  return d.status === 'ACTIVE' && liveRemaining(d, nowMs) <= 0;
}

/** A command was issued that the phone has not acknowledged yet (offline / asleep). */
export function hasPendingCommand(d: Device): boolean {
  return Boolean(d.lastCommand?.id && d.lastCommand.id !== d.lastAckCommandId);
}

export function statusLabel(d: Device, nowMs: number): string {
  if (d.status === 'ACTIVE' && liveRemaining(d, nowMs) <= 0) return 'EXPIRED';
  if (d.status === 'LOCKED') return d.lockReason === 'REMOTE' ? 'LOCKED' : 'EXPIRED';
  return d.status;
}
