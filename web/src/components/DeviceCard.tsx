import { motion } from 'framer-motion';
import {
  BellOff,
  BellRing,
  CircleStop,
  FlaskConical,
  Globe,
  KeyRound,
  Loader2,
  Lock,
  Pause,
  Play,
  Plus,
  ShieldAlert,
  ShieldCheck,
  Smartphone,
  UserRound,
  Volume2,
  Wifi,
  WifiOff,
} from 'lucide-react';
import type { CommandType, Device } from '../lib/types';
import { hasPendingCommand, liveRemaining, needsAttention, statusLabel } from '../lib/live';
import { formatClock, formatPeso } from '../lib/pricing';
import { useAdminData } from '../hooks/useAdminData';
import { useDeviceActions } from './DeviceActions';
import { rise, StatusBadge } from './ui';

const COMMAND_NAME: Record<CommandType, string> = {
  START: 'Start',
  EXTEND: 'Extend',
  PAUSE: 'Pause',
  RESUME: 'Resume',
  LOCK: 'Lock',
  UNLOCK_END: 'End session',
  SILENCE: 'Silence',
  TEST_ALARM: 'Test alarm',
};

/** Coloured hairline along the card's top edge, by state. */
const EDGE: Record<string, string> = {
  ACTIVE: 'via-sky-400/70',
  PAUSED: 'via-amber-400/70',
  LOCKED: 'via-red-500/90',
  EXPIRED: 'via-red-500/90',
};

export function ago(ms: number | undefined, now: number) {
  if (!ms) return 'never';
  const s = Math.max(0, Math.round((now - ms) / 1000));
  if (s < 60) return 'just now';
  if (s < 3600) return `${Math.round(s / 60)}m ago`;
  if (s < 86400) return `${Math.round(s / 3600)}h ago`;
  return `${Math.round(s / 86400)}d ago`;
}

export default function DeviceCard({ device: d, now, index = 0 }: { device: Device; now: number; index?: number }) {
  const a = useDeviceActions();
  const { renterById } = useAdminData();
  const remaining = liveRemaining(d, now);
  const attention = needsAttention(d, now);
  const pending = hasPendingCommand(d);
  const status = statusLabel(d, now);
  const utang = d.renterId ? renterById.get(d.renterId)?.total_utang ?? 0 : 0;
  const lowTime = d.status === 'ACTIVE' && remaining > 0 && remaining <= (d.isTestSession ? 30 : 600);
  const noPin = d.platform && Object.keys(d.unlockPins ?? {}).length === 0;
  const idle = d.status === 'AVAILABLE';

  const caption = idle ? 'Ready to rent' : attention ? 'Time is up' : d.status === 'PAUSED' ? 'Paused with' : 'Time left';
  const clockTone = attention
    ? 'text-red-300'
    : lowTime
      ? 'text-amber-300'
      : idle
        ? 'text-white/[0.16]'
        : 'text-white';

  return (
    <motion.article
      {...rise(index)}
      className={`card group relative flex flex-col overflow-hidden p-5 ${attention ? '!border-red-500/30' : 'card-hover'}`}
    >
      {EDGE[status] && (
        <div className={`absolute inset-x-6 top-0 h-px bg-gradient-to-r from-transparent ${EDGE[status]} to-transparent`} />
      )}
      {attention && (
        <div className="pointer-events-none absolute inset-0 bg-[radial-gradient(420px_180px_at_50%_-40px,rgba(239,68,68,0.16),transparent)]" />
      )}

      <header className="relative flex items-start gap-3">
        <div className="icon-tile h-10 w-10">
          <Smartphone size={18} strokeWidth={1.7} />
        </div>
        <div className="min-w-0 flex-1 pt-0.5">
          <div className="flex items-center gap-2">
            <h3 className="truncate text-[15px] font-semibold tracking-[-0.01em] text-white">{d.label}</h3>
            {d.isTestSession && !idle && (
              <span className="rounded-md bg-white/[0.06] px-1.5 py-px text-[10px] font-semibold tracking-wide text-zinc-300 ring-1 ring-inset ring-white/10">
                TEST
              </span>
            )}
          </div>
          <p className="truncate text-xs text-zinc-500">{d.model || d.email}</p>
        </div>
        <StatusBadge label={status} />
      </header>

      <div className="relative mt-6">
        <div className="eyebrow">{caption}</div>
        <div className={`tabular mt-2 text-[44px] font-semibold leading-none tracking-[-0.04em] ${clockTone}`}>
          {formatClock(remaining, d.isTestSession)}
        </div>
        <div className="mt-3 flex min-h-5 items-center gap-2 text-[13px]">
          {d.renterName && !idle ? (
            <>
              <UserRound size={14} className="shrink-0 text-zinc-500" />
              <span className="truncate font-medium text-zinc-200">{d.renterName}</span>
              {!d.isTestSession && utang > 0 && (
                <span className="tabular ml-auto shrink-0 rounded-md bg-amber-400/10 px-1.5 py-0.5 text-xs font-medium text-amber-300 ring-1 ring-inset ring-amber-400/20">
                  Utang {formatPeso(utang)}
                </span>
              )}
            </>
          ) : (
            <span className="text-zinc-500">Not rented right now</span>
          )}
        </div>
      </div>

      <div className="relative mb-5 mt-4 flex flex-wrap gap-1.5">
        {d.lastSyncAt ? (
          <span className="chip">
            <Wifi size={12} /> Synced {ago(d.lastSyncAt.toMillis(), now)}
          </span>
        ) : (
          <span className="chip">
            <WifiOff size={12} /> Never connected
          </span>
        )}
        {d.platform === 'android' &&
          (d.deviceOwner ? (
            <span className="chip text-emerald-300/90">
              <ShieldCheck size={12} /> Protected
            </span>
          ) : (
            <span className="chip text-amber-300/90">
              <ShieldAlert size={12} /> Not protected
            </span>
          ))}
        {d.platform === 'web' && (
          <span className="chip">
            <Globe size={12} /> Browser
          </span>
        )}
        {d.alarmActive && (
          <span className="chip bg-red-500/10 text-red-300 ring-red-500/25">
            <BellRing size={12} /> Alarm ringing
          </span>
        )}
        {pending && d.lastCommand && (
          <span className="chip bg-amber-400/[0.08] text-amber-200 ring-amber-400/20">
            <Loader2 size={12} className="animate-spin" /> Sending: {COMMAND_NAME[d.lastCommand.type] ?? d.lastCommand.type}
          </span>
        )}
        {noPin && (
          <span className="chip text-amber-300/90">
            <KeyRound size={12} /> No owner PIN
          </span>
        )}
      </div>

      <div className="relative mt-auto flex flex-wrap gap-2 border-t border-white/[0.06] pt-4">
        {idle && (
          <>
            <button className="btn-primary btn-sm flex-1" onClick={() => a.openStart(d)}>
              <Play size={14} className="fill-current" /> Start session
            </button>
            <button className="btn-ghost btn-sm" title="1-minute test, free and not counted in analytics" onClick={() => a.startTest(d)}>
              <FlaskConical size={14} /> Test
            </button>
            <button className="btn-icon h-8 w-8" title="Ring the alarm on the phone for 5 seconds" aria-label="Test alarm" onClick={() => a.testAlarm(d)}>
              <Volume2 size={14} />
            </button>
            <button className="btn-icon h-8 w-8" title="Lock now" aria-label="Lock now" onClick={() => a.confirmLock(d)}>
              <Lock size={14} />
            </button>
          </>
        )}
        {d.status === 'ACTIVE' && !attention && (
          <>
            <button className="btn-primary btn-sm flex-1" onClick={() => a.openExtend(d)}>
              <Plus size={14} /> Extend
            </button>
            <button className="btn-ghost btn-sm" onClick={() => a.pause(d)}>
              <Pause size={14} /> Pause
            </button>
            <button className="btn-icon h-8 w-8" title="Lock now" aria-label="Lock now" onClick={() => a.confirmLock(d)}>
              <Lock size={14} />
            </button>
            <button className="btn-icon h-8 w-8" title="End session (unlock only)" aria-label="End session" onClick={() => a.confirmUnlockOnly(d)}>
              <CircleStop size={14} />
            </button>
          </>
        )}
        {d.status === 'PAUSED' && (
          <>
            <button className="btn-primary btn-sm flex-1" onClick={() => a.resume(d)}>
              <Play size={14} className="fill-current" /> Resume
            </button>
            <button className="btn-ghost btn-sm" onClick={() => a.openExtend(d)}>
              <Plus size={14} /> Extend
            </button>
            <button className="btn-icon h-8 w-8" title="End session (unlock only)" aria-label="End session" onClick={() => a.confirmUnlockOnly(d)}>
              <CircleStop size={14} />
            </button>
          </>
        )}
        {attention && (
          <>
            {d.sessionId && (
              <button className="btn-primary btn-sm flex-1" onClick={() => a.openExtend(d)}>
                <Plus size={14} /> Extend & continue
              </button>
            )}
            <button className="btn-ghost btn-sm" title="End the session (no extra time)" onClick={() => a.confirmUnlockOnly(d)}>
              <CircleStop size={14} /> End
            </button>
            {d.alarmActive && (
              <button className="btn-icon h-8 w-8" title="Silence alarm" aria-label="Silence alarm" onClick={() => a.silence(d)}>
                <BellOff size={14} />
              </button>
            )}
          </>
        )}
      </div>
    </motion.article>
  );
}
