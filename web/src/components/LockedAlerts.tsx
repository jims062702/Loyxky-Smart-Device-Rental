import { AnimatePresence, motion } from 'framer-motion';
import { BellOff, PlusCircle, Siren, Unlock, WifiOff } from 'lucide-react';
import type { Device } from '../lib/types';
import { needsAttention } from '../lib/live';
import { formatPeso } from '../lib/pricing';
import { useAdminData } from '../hooks/useAdminData';
import { useDeviceActions } from './DeviceActions';

/** Pinned at the very top of the dashboard: every LOCKED / EXPIRED unit with quick actions. */
export default function LockedAlerts({ devices, now }: { devices: Device[]; now: number }) {
  const a = useDeviceActions();
  const { renterById } = useAdminData();
  const locked = devices.filter((d) => needsAttention(d, now));

  return (
    <AnimatePresence>
      {locked.length > 0 && (
        <motion.section
          initial={{ opacity: 0, height: 0 }}
          animate={{ opacity: 1, height: 'auto' }}
          exit={{ opacity: 0, height: 0 }}
          className="overflow-hidden"
          aria-label="Locked or expired units"
        >
          <div className="rounded-3xl border border-red-500/40 bg-gradient-to-br from-red-500/15 via-red-500/5 to-transparent p-4 sm:p-5">
            <div className="mb-3 flex items-center gap-2">
              <motion.span
                animate={{ scale: [1, 1.15, 1] }}
                transition={{ repeat: Infinity, duration: 1.2 }}
                className="grid h-8 w-8 place-items-center rounded-full bg-red-500 text-white"
              >
                <Siren size={17} />
              </motion.span>
              <h2 className="text-lg font-black tracking-tight text-red-200">
                Locked / Expired Units <span className="text-red-400">({locked.length})</span>
              </h2>
            </div>
            <div className="grid gap-3 md:grid-cols-2">
              {locked.map((d) => {
                const stale = d.status === 'ACTIVE';
                const utang = d.renterId ? renterById.get(d.renterId)?.total_utang ?? 0 : 0;
                return (
                  <motion.div
                    key={d.id}
                    layout
                    className="rounded-2xl border border-red-500/30 bg-ink-900/80 p-4"
                  >
                    <div className="flex items-start justify-between gap-2">
                      <div>
                        <div className="font-bold">{d.label}</div>
                        <div className="text-sm text-slate-400">
                          {d.renterName ?? 'No renter'}
                          {d.isTestSession ? ' · TEST' : utang > 0 ? ` · utang ${formatPeso(utang)}` : ''}
                        </div>
                      </div>
                      <span className="rounded-full bg-red-500/20 px-2.5 py-0.5 text-[11px] font-bold text-red-300">
                        {d.lockReason === 'REMOTE' ? 'REMOTE LOCK' : 'TIME UP'}
                      </span>
                    </div>
                    {stale && (
                      <p className="mt-2 flex items-center gap-1.5 text-xs text-amber-300">
                        <WifiOff size={12} /> Time is up; the phone locked itself offline and will sync when it reconnects.
                      </p>
                    )}
                    <div className="mt-3 flex flex-wrap gap-2">
                      {d.sessionId && (
                        <button className="btn-primary flex-1" onClick={() => a.openExtend(d)}>
                          <PlusCircle size={16} /> Extend & Continue
                        </button>
                      )}
                      <button className="btn-ghost flex-1" onClick={() => a.confirmUnlockOnly(d)}>
                        <Unlock size={16} /> Unlock Only
                      </button>
                      {(d.alarmActive || stale) && (
                        <button className="btn-warn" onClick={() => a.silence(d)}>
                          <BellOff size={16} /> Silence Alarm
                        </button>
                      )}
                    </div>
                  </motion.div>
                );
              })}
            </div>
          </div>
        </motion.section>
      )}
    </AnimatePresence>
  );
}
