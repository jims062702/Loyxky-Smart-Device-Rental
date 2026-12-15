import { Link } from 'react-router-dom';
import { motion } from 'framer-motion';
import { ArrowRight, Plus, ShieldCheck, Siren, Smartphone, Wallet } from 'lucide-react';
import { useAdminData } from '../hooks/useAdminData';
import { useNow } from '../hooks/useNow';
import { liveRemaining, needsAttention } from '../lib/live';
import { formatPeso } from '../lib/pricing';
import type { Device } from '../lib/types';
import DeviceCard from '../components/DeviceCard';
import LockedAlerts from '../components/LockedAlerts';
import { useDeviceActions } from '../components/DeviceActions';
import { Empty, PageHeader, rise, STATUS, StatCard } from '../components/ui';

const rank = (d: Device, now: number) =>
  needsAttention(d, now) ? 0 : d.status === 'ACTIVE' ? 1 : d.status === 'PAUSED' ? 2 : 3;

export default function Dashboard() {
  const { devices, renters, loading } = useAdminData();
  const now = useNow(1000);
  const a = useDeviceActions();

  const sorted = [...devices].sort((x, y) => rank(x, now) - rank(y, now) || liveRemaining(x, now) - liveRemaining(y, now));
  const count = (f: (d: Device) => boolean) => devices.filter(f).length;
  const locked = count((d) => needsAttention(d, now));
  const active = count((d) => d.status === 'ACTIVE' && !needsAttention(d, now));
  const paused = count((d) => d.status === 'PAUSED');
  const available = count((d) => d.status === 'AVAILABLE');
  const outstanding = renters.reduce((s, r) => s + (r.total_utang || 0), 0);
  const owing = renters.filter((r) => r.total_utang > 0).length;
  const today = new Date(now).toLocaleDateString('en-PH', { weekday: 'long', month: 'long', day: 'numeric' });

  return (
    <div className="space-y-8">
      <PageHeader
        eyebrow={today}
        title="Overview"
        sub={
          devices.length === 0
            ? 'Add a phone to start renting.'
            : `${active + paused} of ${devices.length} ${devices.length === 1 ? 'phone' : 'phones'} rented right now`
        }
        actions={
          <button className="btn-primary h-10 px-4" onClick={() => a.openStart()} disabled={devices.length === 0}>
            <Plus size={16} /> Start session
          </button>
        }
      />

      <LockedAlerts devices={devices} now={now} />

      <div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
        <Fleet
          total={devices.length}
          parts={[
            { key: 'ACTIVE', n: active },
            { key: 'PAUSED', n: paused },
            { key: 'LOCKED', n: locked },
            { key: 'AVAILABLE', n: available },
          ]}
        />
        <StatCard
          index={1}
          stat={{
            label: 'Need attention',
            value: locked,
            tone: locked > 0 ? 'text-red-300' : 'text-white',
            sub: locked > 0 ? 'Locked or out of time' : 'Everything is running',
            icon: locked > 0 ? <Siren /> : <ShieldCheck />,
          }}
        />
        <StatCard
          index={2}
          stat={{
            label: 'Utang owed',
            value: formatPeso(outstanding),
            sub: owing === 0 ? 'Nobody owes anything' : `${owing} ${owing === 1 ? 'renter' : 'renters'} owe`,
            icon: <Wallet />,
          }}
        />
      </div>

      <section className="space-y-4">
        <div className="flex items-center justify-between gap-3">
          <div className="flex items-center gap-2.5">
            <h2 className="section-title">Phones</h2>
            <span className="tabular rounded-full bg-white/[0.06] px-2 py-0.5 text-xs font-medium text-zinc-400 ring-1 ring-inset ring-white/[0.06]">
              {devices.length}
            </span>
          </div>
          <Link to="/devices" className="btn-quiet btn-sm -mr-2">
            Manage phones <ArrowRight size={14} />
          </Link>
        </div>

        {!loading && devices.length === 0 ? (
          <Empty icon={<Smartphone />} title="No rental phones yet">
            Add your first phone in{' '}
            <Link className="font-medium text-zinc-200 underline decoration-white/20 underline-offset-4 hover:decoration-white/60" to="/devices?add=1">
              Devices
            </Link>
            , then scan its QR code with the LOYXKY app on that phone.
          </Empty>
        ) : (
          <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-3">
            {sorted.map((d, i) => (
              <DeviceCard key={d.id} device={d} now={now} index={i} />
            ))}
            <AddPhoneTile index={sorted.length} />
          </div>
        )}
      </section>
    </div>
  );
}

/** How the phones split by state, as one thin bar with a labelled legend. */
function Fleet({ total, parts }: { total: number; parts: { key: string; n: number }[] }) {
  const shown = parts.filter((p) => p.n > 0);
  return (
    <motion.div {...rise(0)} className="card col-span-2 p-4 sm:p-5">
      <div className="flex items-start justify-between gap-3">
        <div className="text-[13px] text-zinc-400">Phones</div>
        <div className="icon-tile -mr-1 -mt-1 h-8 w-8 text-zinc-400">
          <Smartphone size={16} />
        </div>
      </div>
      <div className="mt-3 flex items-baseline gap-2">
        <span className="tabular text-[26px] font-semibold leading-none tracking-[-0.02em] text-white">{total}</span>
        <span className="text-[13px] text-zinc-500">{total === 1 ? 'phone' : 'phones'} in your shop</span>
      </div>

      <div className="mt-5 flex h-2 gap-[2px] overflow-hidden rounded-full bg-white/[0.05]" role="img" aria-label={parts.map((p) => `${STATUS[p.key].text} ${p.n}`).join(', ')}>
        {shown.map((p) => (
          <motion.div
            key={p.key}
            initial={{ flexGrow: 0 }}
            animate={{ flexGrow: p.n }}
            transition={{ duration: 0.7, ease: [0.22, 1, 0.36, 1] }}
            className={`h-full basis-0 first:rounded-l-full last:rounded-r-full ${STATUS[p.key].dot}`}
          />
        ))}
      </div>

      <dl className="mt-4 grid grid-cols-2 gap-x-4 gap-y-2 sm:grid-cols-4">
        {parts.map((p) => (
          <div key={p.key} className="flex items-center gap-2 text-[13px]">
            <span className={`h-2 w-2 shrink-0 rounded-full ${STATUS[p.key].dot} ${p.n === 0 ? 'opacity-30' : ''}`} />
            <dt className="text-zinc-400">{STATUS[p.key].text}</dt>
            <dd className="tabular ml-auto font-medium text-zinc-100 sm:ml-0">{p.n}</dd>
          </div>
        ))}
      </dl>
    </motion.div>
  );
}

function AddPhoneTile({ index }: { index: number }) {
  return (
    <motion.div {...rise(index)}>
      <Link
        to="/devices?add=1"
        className="group flex h-full min-h-[260px] flex-col items-center justify-center rounded-2xl border border-dashed border-white/[0.1] bg-white/[0.01] p-6 text-center transition-colors hover:border-white/[0.2] hover:bg-white/[0.025]"
      >
        <div className="icon-tile h-11 w-11 text-zinc-400 transition-colors group-hover:text-white">
          <Plus size={20} />
        </div>
        <div className="mt-4 text-[14px] font-semibold text-zinc-200">Add a phone</div>
        <div className="mt-1 max-w-[220px] text-[13px] text-zinc-500">Create its account, then sign it in by scanning a QR code.</div>
      </Link>
    </motion.div>
  );
}
