import { Link } from 'react-router-dom';
import { Play, Smartphone } from 'lucide-react';
import { useAdminData } from '../hooks/useAdminData';
import { useNow } from '../hooks/useNow';
import { liveRemaining, needsAttention } from '../lib/live';
import { formatPeso } from '../lib/pricing';
import type { Device } from '../lib/types';
import DeviceCard from '../components/DeviceCard';
import LockedAlerts from '../components/LockedAlerts';
import { useDeviceActions } from '../components/DeviceActions';
import { Empty } from '../components/ui';

const rank = (d: Device, now: number) =>
  needsAttention(d, now) ? 0 : d.status === 'ACTIVE' ? 1 : d.status === 'PAUSED' ? 2 : 3;

export default function Dashboard() {
  const { devices, renters, loading } = useAdminData();
  const now = useNow(1000);
  const a = useDeviceActions();

  const sorted = [...devices].sort((x, y) => rank(x, now) - rank(y, now) || liveRemaining(x, now) - liveRemaining(y, now));
  const count = (f: (d: Device) => boolean) => devices.filter(f).length;
  const outstanding = renters.reduce((s, r) => s + (r.total_utang || 0), 0);

  const tiles = [
    { label: 'Active', value: count((d) => d.status === 'ACTIVE' && !needsAttention(d, now)), tone: 'text-sky-300' },
    { label: 'Paused', value: count((d) => d.status === 'PAUSED'), tone: 'text-amber-300' },
    { label: 'Locked / Expired', value: count((d) => needsAttention(d, now)), tone: 'text-red-300' },
    { label: 'Available', value: count((d) => d.status === 'AVAILABLE'), tone: 'text-emerald-300' },
    { label: 'Outstanding utang', value: formatPeso(outstanding), tone: 'text-amber-200' },
  ];

  return (
    <div className="space-y-6">
      {/* Locked phones first */}
      <LockedAlerts devices={devices} now={now} />

      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-black tracking-tight">Dashboard</h1>
          <p className="text-sm text-slate-400">₱10.00 = 1 hour · countdowns run on each phone, synced on events only</p>
        </div>
        <button className="btn-primary" onClick={() => a.openStart()}>
          <Play size={16} /> Start Session
        </button>
      </div>

      <div className="grid grid-cols-2 gap-3 sm:grid-cols-3 lg:grid-cols-5">
        {tiles.map((t) => (
          <div key={t.label} className="card p-4">
            <div className="text-xs font-medium text-slate-400">{t.label}</div>
            <div className={`tabular mt-1 text-2xl font-black ${t.tone}`}>{t.value}</div>
          </div>
        ))}
      </div>

      {!loading && devices.length === 0 ? (
        <Empty icon={<Smartphone size={36} />} title="No rental units yet">
          Provision your first phone in <Link className="text-brand-300 underline" to="/devices">Devices</Link>, then sign that
          account in on the phone's LOYXKY app.
        </Empty>
      ) : (
        <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-3">
          {sorted.map((d) => (
            <DeviceCard key={d.id} device={d} now={now} />
          ))}
        </div>
      )}
    </div>
  );
}
