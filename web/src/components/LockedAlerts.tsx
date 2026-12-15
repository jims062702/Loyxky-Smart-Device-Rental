import { motion } from 'framer-motion';
import { BellOff, CircleStop, Plus, Siren } from 'lucide-react';
import type { Device } from '../lib/types';
import { needsAttention } from '../lib/live';
import { formatPeso } from '../lib/pricing';
import { useAdminData } from '../hooks/useAdminData';
import { useDeviceActions } from './DeviceActions';
import { EASE } from './ui';

/** Top of the dashboard: every locked / time-up phone with its quick actions. */
export default function LockedAlerts({ devices, now }: { devices: Device[]; now: number }) {
  const a = useDeviceActions();
  const { renterById } = useAdminData();
  const locked = devices.filter((d) => needsAttention(d, now));
  if (locked.length === 0) return null;

  return (
    <motion.section
      initial={{ opacity: 0, y: 8 }}
      animate={{ opacity: 1, y: 0 }}
      transition={{ duration: 0.35, ease: EASE }}
      className="relative overflow-hidden rounded-2xl border border-red-500/25 bg-[linear-gradient(180deg,rgba(239,68,68,0.10),rgba(239,68,68,0.03))] shadow-[inset_0_1px_0_rgba(255,255,255,0.05),0_20px_40px_-28px_rgba(239,68,68,0.5)]"
      aria-label="Phones that need attention"
    >
      <div className="flex items-center gap-3 border-b border-red-500/15 px-5 py-3.5">
        <div className="grid h-8 w-8 place-items-center rounded-lg bg-red-500/15 text-red-300 ring-1 ring-inset ring-red-500/30">
          <Siren size={16} />
        </div>
        <div>
          <div className="text-[14px] font-semibold text-red-100">
            {locked.length === 1 ? '1 phone needs attention' : `${locked.length} phones need attention`}
          </div>
          <div className="text-xs text-red-200/60">Collect payment, then extend or unlock.</div>
        </div>
      </div>
      <ul className="divide-y divide-red-500/10">
        {locked.map((d) => {
          const offline = d.status === 'ACTIVE';
          const utang = d.renterId ? renterById.get(d.renterId)?.total_utang ?? 0 : 0;
          return (
            <li key={d.id} className="flex flex-wrap items-center gap-x-4 gap-y-2 px-5 py-3.5">
              <div className="min-w-0 flex-1">
                <div className="text-sm font-medium text-white">
                  {d.label}{' '}
                  <span className="font-normal text-zinc-500">
                    · {d.lockReason === 'REMOTE' ? 'Locked by you' : 'Time is up'}
                  </span>
                </div>
                <div className="text-xs text-zinc-500">
                  {d.renterName ?? 'No renter'}
                  {d.isTestSession ? ' · test' : utang > 0 ? ` · utang ${formatPeso(utang)}` : ''}
                  {offline && ' · phone is offline; it locked itself and will sync later'}
                </div>
              </div>
              <div className="flex gap-2">
                {d.sessionId && (
                  <button className="btn-primary btn-sm" onClick={() => a.openExtend(d)}>
                    <Plus size={14} /> Extend & continue
                  </button>
                )}
                <button className="btn-ghost btn-sm" onClick={() => a.confirmUnlockOnly(d)}>
                  <CircleStop size={14} /> End session
                </button>
                {(d.alarmActive || offline) && (
                  <button className="btn-icon h-8 w-8" title="Silence alarm" aria-label="Silence alarm" onClick={() => a.silence(d)}>
                    <BellOff size={14} />
                  </button>
                )}
              </div>
            </li>
          );
        })}
      </ul>
    </motion.section>
  );
}
