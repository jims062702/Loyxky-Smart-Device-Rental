import { useEffect, useMemo, useState } from 'react';
import { collection, getDocs, orderBy, query, Timestamp, where } from 'firebase/firestore';
import {
  Bar,
  BarChart,
  CartesianGrid,
  LabelList,
  ResponsiveContainer,
  Tooltip,
  XAxis,
  YAxis,
  type TooltipProps,
} from 'recharts';
import { FlaskConical, Info, Table2, BarChart3 } from 'lucide-react';
import { db } from '../lib/firebase';
import { dayKey, formatPeso } from '../lib/pricing';
import type { RentalEvent } from '../lib/types';
import { useAdminData } from '../hooks/useAdminData';

// Categorical slots 1–2, dark steps (validated vs. the #0F1729 card surface: CVD ΔE 27.5, contrast ≥ 3:1).
const SERIES = { cash: '#338ced', utang: '#e76624' };
const AXIS = '#94a3b8';
const GRID = 'rgba(255,255,255,0.06)';

const RANGES = [7, 14, 30] as const;

interface DayRow {
  day: string;
  label: string;
  cash: number;
  utang: number;
}

export default function Analytics() {
  const { renters, devices } = useAdminData();
  const [range, setRange] = useState<(typeof RANGES)[number]>(14);
  const [events, setEvents] = useState<RentalEvent[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [asTable, setAsTable] = useState(false);

  // One-shot read per range change (no live listener → minimal Spark-plan reads).
  useEffect(() => {
    let cancelled = false;
    setLoading(true);
    const since = new Date();
    since.setHours(0, 0, 0, 0);
    since.setDate(since.getDate() - (range - 1));
    getDocs(query(collection(db, 'events'), where('at', '>=', Timestamp.fromDate(since)), orderBy('at')))
      .then((snap) => {
        if (cancelled) return;
        setEvents(snap.docs.map((d) => ({ ...(d.data() as RentalEvent), id: d.id })));
        setError('');
      })
      .catch((e) => !cancelled && setError((e as Error).message))
      .finally(() => !cancelled && setLoading(false));
    return () => {
      cancelled = true;
    };
  }, [range]);

  const stats = useMemo(() => {
    const days: DayRow[] = [];
    for (let i = range - 1; i >= 0; i--) {
      const d = new Date();
      d.setDate(d.getDate() - i);
      days.push({
        day: dayKey(d),
        label: d.toLocaleDateString('en-PH', { month: 'short', day: 'numeric' }),
        cash: 0,
        utang: 0,
      });
    }
    const byDay = new Map(days.map((r) => [r.day, r]));
    const usage = new Map<string, number>();
    let cash = 0;
    let newUtang = 0;
    let paidBack = 0;
    let sessions = 0;
    let tests = 0;
    let seconds = 0;

    for (const e of events) {
      if (e.isTestSession || e.type === 'TEST_MODE_RUN') {
        if (e.type === 'TEST_MODE_RUN') tests++;
        continue; // test sessions are excluded from revenue, utang and usage
      }
      const row = byDay.get(e.dayKey);
      const charge = e.type === 'SESSION_START' || e.type === 'SESSION_EXTEND';
      if (charge) {
        if (e.paid) {
          cash += e.amount;
          if (row) row.cash += e.amount;
        } else {
          newUtang += e.amount;
          if (row) row.utang += e.amount;
        }
        seconds += e.seconds;
        usage.set(e.deviceLabel || e.deviceId, (usage.get(e.deviceLabel || e.deviceId) ?? 0) + e.seconds / 3600);
      }
      if (e.type === 'SESSION_START') sessions++;
      if (e.type === 'UTANG_PAYMENT') {
        cash += e.amount;
        paidBack += e.amount;
        if (row) row.cash += e.amount;
      }
    }
    const usageRows = [...usage.entries()]
      .map(([label, hours]) => ({ label, hours: Math.round(hours * 10) / 10 }))
      .sort((a, b) => b.hours - a.hours);
    return { days, usageRows, cash, newUtang, paidBack, sessions, tests, hours: seconds / 3600 };
  }, [events, range]);

  const outstanding = renters.reduce((s, r) => s + (r.total_utang || 0), 0);
  const debtors = [...renters].filter((r) => r.total_utang > 0).sort((a, b) => b.total_utang - a.total_utang).slice(0, 5);

  const tiles = [
    { label: 'Cash collected', value: formatPeso(stats.cash), sub: `incl. ${formatPeso(stats.paidBack)} utang paid back` },
    { label: 'New unpaid utang', value: formatPeso(stats.newUtang), sub: `last ${range} days` },
    { label: 'Outstanding utang', value: formatPeso(outstanding), sub: `${renters.filter((r) => r.total_utang > 0).length} renters owe (all-time)` },
    { label: 'Hours rented', value: stats.hours.toFixed(1), sub: `${stats.sessions} sessions` },
  ];

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-end justify-between gap-3">
        <div>
          <h1 className="text-2xl font-black tracking-tight">Analytics</h1>
          <p className="text-sm text-slate-400">From discrete events only. Test sessions are excluded.</p>
        </div>
        {/* Filters: one row above the charts */}
        <div className="flex items-center gap-2">
          <div className="flex rounded-xl border border-white/10 bg-ink-900 p-1" role="radiogroup" aria-label="Date range">
            {RANGES.map((r) => (
              <button
                key={r}
                role="radio"
                aria-checked={range === r}
                onClick={() => setRange(r)}
                className={`rounded-lg px-3 py-1.5 text-sm font-semibold ${range === r ? 'bg-white/10 text-white' : 'text-slate-400'}`}
              >
                {r}d
              </button>
            ))}
          </div>
          <button className="btn-ghost px-3 py-2" onClick={() => setAsTable((t) => !t)} aria-pressed={asTable}>
            {asTable ? <BarChart3 size={16} /> : <Table2 size={16} />} {asTable ? 'Chart' : 'Table'}
          </button>
        </div>
      </div>

      {error && <p className="rounded-xl bg-red-500/10 p-3 text-sm text-red-300">{error}</p>}

      <div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
        {tiles.map((t) => (
          <div key={t.label} className="card p-4">
            <div className="text-xs font-medium text-slate-400">{t.label}</div>
            <div className="tabular mt-1 text-2xl font-black text-white">{loading ? '…' : t.value}</div>
            <div className="mt-0.5 text-xs text-slate-500">{t.sub}</div>
          </div>
        ))}
      </div>

      {/* Chart 1: cash vs unpaid utang per day */}
      <section className="card p-5">
        <div className="mb-4 flex flex-wrap items-center justify-between gap-3">
          <h2 className="font-bold">Cash collected vs. unpaid utang, per day</h2>
          <Legend items={[{ color: SERIES.cash, label: 'Cash collected' }, { color: SERIES.utang, label: 'Unpaid (added to utang)' }]} />
        </div>
        {asTable ? (
          <DayTable rows={stats.days} />
        ) : (
          <div className="h-72">
            <ResponsiveContainer width="100%" height="100%">
              <BarChart data={stats.days} barGap={2} barCategoryGap="22%" margin={{ top: 8, right: 8, bottom: 0, left: 0 }}>
                <CartesianGrid vertical={false} stroke={GRID} />
                <XAxis dataKey="label" tick={{ fill: AXIS, fontSize: 11 }} tickLine={false} axisLine={{ stroke: GRID }} interval="preserveStartEnd" minTickGap={12} />
                <YAxis tick={{ fill: AXIS, fontSize: 11 }} tickLine={false} axisLine={false} width={48} tickFormatter={(v: number) => `₱${v}`} />
                <Tooltip cursor={{ fill: 'rgba(255,255,255,0.04)' }} content={<PesoTooltip />} />
                <Bar dataKey="cash" name="Cash collected" fill={SERIES.cash} radius={[4, 4, 0, 0]} maxBarSize={22} />
                <Bar dataKey="utang" name="Unpaid utang" fill={SERIES.utang} radius={[4, 4, 0, 0]} maxBarSize={22} />
              </BarChart>
            </ResponsiveContainer>
          </div>
        )}
      </section>

      <div className="grid gap-6 lg:grid-cols-5">
        {/* Chart 2: unit usage */}
        <section className="card p-5 lg:col-span-3">
          <h2 className="mb-4 font-bold">Unit usage: hours rented per phone</h2>
          {stats.usageRows.length === 0 ? (
            <p className="py-10 text-center text-sm text-slate-500">No paid or unpaid rentals in this range yet.</p>
          ) : asTable ? (
            <table className="w-full text-sm">
              <tbody>
                {stats.usageRows.map((u) => (
                  <tr key={u.label} className="border-b border-white/5 last:border-0">
                    <td className="py-2">{u.label}</td>
                    <td className="tabular py-2 text-right font-semibold">{u.hours} h</td>
                  </tr>
                ))}
              </tbody>
            </table>
          ) : (
            <div style={{ height: Math.max(160, stats.usageRows.length * 44) }}>
              <ResponsiveContainer width="100%" height="100%">
                <BarChart data={stats.usageRows} layout="vertical" margin={{ top: 0, right: 48, bottom: 0, left: 0 }}>
                  <CartesianGrid horizontal={false} stroke={GRID} />
                  <XAxis type="number" tick={{ fill: AXIS, fontSize: 11 }} tickLine={false} axisLine={false} tickFormatter={(v: number) => `${v}h`} />
                  <YAxis type="category" dataKey="label" tick={{ fill: '#cbd5e1', fontSize: 12 }} tickLine={false} axisLine={false} width={140} />
                  <Tooltip cursor={{ fill: 'rgba(255,255,255,0.04)' }} content={<HoursTooltip />} />
                  <Bar dataKey="hours" fill={SERIES.cash} radius={[0, 4, 4, 0]} maxBarSize={20}>
                    <LabelList dataKey="hours" position="right" formatter={(v: number) => `${v}h`} style={{ fill: '#e2e8f0', fontSize: 12, fontWeight: 600 }} />
                  </Bar>
                </BarChart>
              </ResponsiveContainer>
            </div>
          )}
          <p className="mt-3 text-xs text-slate-500">
            Live units right now: {devices.filter((d) => d.status === 'ACTIVE').length} active /{' '}
            {devices.length} total.
          </p>
        </section>

        {/* Top debtors */}
        <section className="card p-5 lg:col-span-2">
          <h2 className="mb-3 font-bold">Highest utang balances</h2>
          {debtors.length === 0 ? (
            <p className="py-8 text-center text-sm text-slate-500">Nobody owes anything. 🎉</p>
          ) : (
            <ul className="divide-y divide-white/5">
              {debtors.map((r) => (
                <li key={r.id} className="flex items-center justify-between py-2.5 text-sm">
                  <span>{r.name}</span>
                  <span className="tabular font-bold text-slate-100">{formatPeso(r.total_utang)}</span>
                </li>
              ))}
            </ul>
          )}
          <div className="mt-4 flex items-center gap-2 rounded-xl bg-ink-900 p-3 text-xs text-slate-400">
            <FlaskConical size={14} className="shrink-0 text-fuchsia-300" />
            {stats.tests} test run{stats.tests === 1 ? '' : 's'} in this range, excluded from all totals.
          </div>
        </section>
      </div>

      <p className="flex items-start gap-2 text-xs text-slate-500">
        <Info size={14} className="mt-0.5 shrink-0" />
        Cash collected = paid session starts and extensions + utang payments. Unpaid = starts and extensions marked
        "Unpaid (Add to Utang)". Days use this browser's local date.
      </p>
    </div>
  );
}

function Legend({ items }: { items: { color: string; label: string }[] }) {
  return (
    <div className="flex flex-wrap items-center gap-4 text-xs text-slate-300">
      {items.map((i) => (
        <span key={i.label} className="flex items-center gap-1.5">
          <span className="h-2.5 w-2.5 rounded-sm" style={{ background: i.color }} />
          {i.label}
        </span>
      ))}
    </div>
  );
}

function PesoTooltip({ active, payload, label }: TooltipProps<number, string>) {
  if (!active || !payload?.length) return null;
  return (
    <div className="rounded-xl border border-white/10 bg-ink-800/95 px-3 py-2 text-xs shadow-xl">
      <div className="mb-1 font-semibold text-slate-200">{label}</div>
      {payload.map((p) => (
        <div key={String(p.dataKey)} className="flex items-center gap-2 text-slate-300">
          <span className="h-2 w-2 rounded-sm" style={{ background: p.color }} />
          <span className="flex-1">{p.name}</span>
          <span className="tabular font-semibold text-white">{formatPeso(Number(p.value))}</span>
        </div>
      ))}
    </div>
  );
}

function HoursTooltip({ active, payload, label }: TooltipProps<number, string>) {
  if (!active || !payload?.length) return null;
  return (
    <div className="rounded-xl border border-white/10 bg-ink-800/95 px-3 py-2 text-xs shadow-xl">
      <div className="font-semibold text-slate-200">{label}</div>
      <div className="tabular text-white">{payload[0].value} hours rented</div>
    </div>
  );
}

function DayTable({ rows }: { rows: DayRow[] }) {
  return (
    <div className="max-h-72 overflow-y-auto">
      <table className="w-full text-sm">
        <thead className="sticky top-0 bg-ink-850 text-xs uppercase tracking-wide text-slate-400">
          <tr>
            <th className="py-2 text-left">Day</th>
            <th className="py-2 text-right">Cash collected</th>
            <th className="py-2 text-right">Unpaid utang</th>
          </tr>
        </thead>
        <tbody>
          {[...rows].reverse().map((r) => (
            <tr key={r.day} className="border-b border-white/5 last:border-0">
              <td className="py-2">{r.label}</td>
              <td className="tabular py-2 text-right">{formatPeso(r.cash)}</td>
              <td className="tabular py-2 text-right">{formatPeso(r.utang)}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}
