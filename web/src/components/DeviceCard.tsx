import { motion } from 'framer-motion';
import {
  BellOff,
  CloudOff,
  FlaskConical,
  Lock,
  Pause,
  Play,
  PlusCircle,
  ShieldCheck,
  ShieldAlert,
  Unlock,
  Volume2,
  Clock,
} from 'lucide-react';
import type { Device } from '../lib/types';
import { hasPendingCommand, liveRemaining, needsAttention, statusLabel } from '../lib/live';
import { formatClock, formatPeso } from '../lib/pricing';
import { useAdminData } from '../hooks/useAdminData';
import { useDeviceActions } from './DeviceActions';
import { StatusBadge } from './ui';

function ago(ms: number | undefined, now: number) {
  if (!ms) return 'never';
  const s = Math.max(0, Math.round((now - ms) / 1000));
  if (s < 60) return `${s}s ago`;
  if (s < 3600) return `${Math.round(s / 60)}m ago`;
  if (s < 86400) return `${Math.round(s / 3600)}h ago`;
  return `${Math.round(s / 86400)}d ago`;
}

export default function DeviceCard({ device: d, now }: { device: Device; now: number }) {
  const a = useDeviceActions();
  const { renterById } = useAdminData();
  const remaining = liveRemaining(d, now);
  const label = statusLabel(d, now);
  const attention = needsAttention(d, now);
  const pending = hasPendingCommand(d);
  const utang = d.renterId ? renterById.get(d.renterId)?.total_utang ?? 0 : 0;
  const lowTime = d.status === 'ACTIVE' && remaining > 0 && remaining <= (d.isTestSession ? 30 : 600);

  return (
    <motion.div
      layout
      initial={{ opacity: 0, y: 8 }}
      animate={{ opacity: 1, y: 0 }}
      className={`card flex flex-col p-4 ${attention ? 'shadow-danger' : d.status === 'ACTIVE' ? 'shadow-glow' : ''}`}
    >
      <div className="flex items-start justify-between gap-3">
        <div className="min-w-0">
          <div className="flex items-center gap-2">
            <h3 className="truncate font-bold">{d.label}</h3>
            {d.isTestSession && d.status !== 'AVAILABLE' && (
              <span className="rounded bg-fuchsia-500/20 px-1.5 py-0.5 text-[10px] font-bold text-fuchsia-300">TEST</span>
            )}
          </div>
          <p className="truncate text-xs text-slate-500">{d.model || d.email}</p>
          {d.platform && Object.keys(d.unlockPins ?? {}).length === 0 && (
            <p className="mt-0.5 text-[11px] text-amber-300">No owner PIN yet · Devices → Add PIN</p>
          )}
        </div>
        <StatusBadge label={label} />
      </div>

      <div className="my-4 flex items-end justify-between gap-3">
        <div>
          <div
            className={`tabular font-mono text-3xl font-bold ${
              attention ? 'text-red-400' : lowTime ? 'text-amber-300' : d.status === 'AVAILABLE' ? 'text-slate-600' : 'text-white'
            }`}
          >
            {formatClock(remaining, d.isTestSession)}
          </div>
          <div className="text-xs text-slate-500">
            {d.status === 'PAUSED' ? 'paused — time frozen' : d.status === 'AVAILABLE' ? 'ready to rent' : 'remaining'}
          </div>
        </div>
        {d.renterName && d.status !== 'AVAILABLE' && (
          <div className="text-right text-sm">
            <div className="font-semibold">{d.renterName}</div>
            {!d.isTestSession && <div className={`text-xs ${utang > 0 ? 'text-amber-300' : 'text-slate-500'}`}>Utang {formatPeso(utang)}</div>}
          </div>
        )}
      </div>

      <div className="mb-3 flex flex-wrap items-center gap-x-3 gap-y-1 text-[11px] text-slate-500">
        <span className="flex items-center gap-1">
          <Clock size={11} /> synced {ago(d.lastSyncAt?.toMillis(), now)}
        </span>
        {d.platform === 'android' &&
          (d.deviceOwner ? (
            <span className="flex items-center gap-1 text-emerald-400/80"><ShieldCheck size={11} /> Device Owner</span>
          ) : (
            <span className="flex items-center gap-1 text-amber-400/80"><ShieldAlert size={11} /> not Device Owner</span>
          ))}
        {d.platform === 'web' && <span>browser (soft-lock)</span>}
        {d.alarmActive && <span className="flex items-center gap-1 text-red-400"><Volume2 size={11} /> alarm on</span>}
        {pending && (
          <span className="flex items-center gap-1 text-amber-300">
            <CloudOff size={11} /> {d.lastCommand?.type} waiting for phone
          </span>
        )}
      </div>

      <div className="mt-auto flex flex-wrap gap-2">
        {d.status === 'AVAILABLE' && (
          <>
            <button className="btn-primary flex-1" onClick={() => a.openStart(d)}>
              <Play size={16} /> Start Session
            </button>
            <button className="btn-ghost" title="Test Unit - 1 Min (₱0, excluded from revenue)" onClick={() => a.startTest(d)}>
              <FlaskConical size={16} /> Test 1 Min
            </button>
            <button className="btn-ghost" title="Play the alarm on the phone for 5 s" onClick={() => a.testAlarm(d)}>
              <Volume2 size={16} />
            </button>
            <button className="btn-ghost" title="Remote lock" onClick={() => a.confirmLock(d)}>
              <Lock size={16} />
            </button>
          </>
        )}
        {d.status === 'ACTIVE' && !attention && (
          <>
            <button className="btn-primary flex-1" onClick={() => a.openExtend(d)}>
              <PlusCircle size={16} /> Extend
            </button>
            <button className="btn-ghost" onClick={() => a.pause(d)}>
              <Pause size={16} /> Pause
            </button>
            <button className="btn-ghost" title="Remote lock" onClick={() => a.confirmLock(d)}>
              <Lock size={16} />
            </button>
            <button className="btn-ghost" title="Unlock Only (End Session)" onClick={() => a.confirmUnlockOnly(d)}>
              <Unlock size={16} />
            </button>
          </>
        )}
        {d.status === 'PAUSED' && (
          <>
            <button className="btn-primary flex-1" onClick={() => a.resume(d)}>
              <Play size={16} /> Resume
            </button>
            <button className="btn-ghost" onClick={() => a.openExtend(d)}>
              <PlusCircle size={16} /> Extend
            </button>
            <button className="btn-ghost" title="Unlock Only (End Session)" onClick={() => a.confirmUnlockOnly(d)}>
              <Unlock size={16} />
            </button>
          </>
        )}
        {attention && (
          <>
            {d.sessionId && (
              <button className="btn-primary flex-1" onClick={() => a.openExtend(d)}>
                <PlusCircle size={16} /> Extend & Continue
              </button>
            )}
            <button className="btn-ghost flex-1" onClick={() => a.confirmUnlockOnly(d)}>
              <Unlock size={16} /> Unlock Only
            </button>
            {d.alarmActive && (
              <button className="btn-warn" onClick={() => a.silence(d)}>
                <BellOff size={16} /> Silence
              </button>
            )}
          </>
        )}
      </div>
    </motion.div>
  );
}
