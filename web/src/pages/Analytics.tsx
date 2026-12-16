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
import { Table2, BarChart3 } from 'lucide-react';
import { db } from '../lib/firebase';
import { dayKey, formatPeso } from '../lib/pricing';
import type { RentalEvent } from '../lib/types';
import { useAdminData } from '../hooks/useAdminData';
import { PageHeader, Segmented, StatStrip } from '../components/ui';

// Categorical slots 1–2, dark steps. Validated against the #111114 card surface:
// CVD ΔE 27.5, normal-vision ΔE 33.3, contrast ≥ 3:1.
const SERIES = { cash: '#338ced', utang: '#e76624' };
const AXIS = '#71717a'; // zinc-500
const LABEL = '#d4d4d8'; // zinc-300
const GRID = 'rgba(255,255,255,0.06)';

const RANGES = [7, 14, 30] as const;
type Range = (typeof RANGES)[number];

interface DayRow {
  day: string;
  label: string;
  cash: number;
  utang: number;
}

export default function Analytics() {
  const { renters, devices } = useAdminData();
  const [range, setRange] = useState<Range>(14);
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
      // Time sold: on a phone (start / extend), or added to a renter's saved time (TIME_PURCHASE, no phone).
      // A start that uses saved time only carries the time bought then, so no second is counted twice.
      const charge = e.type === 'SESSION_START' || e.type === 'SESSION_EXTEND' || e.type === 'TIME_PURCHASE';
      if (charge) {
        if (e.paid) {
          cash += e.amount;
          if (row) row.cash += e.amount;
        } else {
          newUtang += e.amount;
          if (row) row.utang += e.amount;
        }
        seconds += e.seconds;
        if (e.deviceId) {
          usage.set(e.deviceLabel || e.deviceId, (usage.get(e.deviceLabel || e.deviceId) ?? 0) + e.seconds / 3600);
        }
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
  const owing = renters.filter((r) => r.total_utang > 0);
  const debtors = [...owing].sort((a, b) => b.total_utang - a.total_utang).slice(0, 5);
  const dash = (v: string) => (loading ? '—' : v);

  return (
    <div className="space-y-6">
      <PageHeader
        title="Analytics"
        sub="Test sessions are left out of every number."
        actions={
          <>
            <Segmented
              label="Date range"
              value={String(range)}
              onChange={(v) => setRange(Number(v) as Range)}
              options={RANGES.map((r) => ({ value: String(r), label: `${r} days` }))}
            />
            <button className="btn-ghost" onClick={() => setAsTable((t) => !t)} aria-pressed={asTable}>
              {asTable ? <BarChart3 size={15} /> : <Table2 size={15} />} {asTable ? 'Chart' : 'Table'}
            </button>
          </>
        }
      />

      {error && <p className="rounded-md border border-red-500/30 px-3 py-2 text-sm text-red-300">{error}</p>}

      <StatStrip
        items={[
          { label: 'Cash collected', value: dash(formatPeso(stats.cash)), sub: `${formatPeso(stats.paidBack)} of it was utang paid back` },
          { label: 'New utang', value: dash(formatPeso(stats.newUtang)), sub: `Last ${range} days` },
          { label: 'Utang still owed', value: formatPeso(outstanding), sub: `${owing.length} ${owing.length === 1 ? 'renter' : 'renters'}, all time` },
          { label: 'Hours sold', value: dash(stats.hours.toFixed(1)), sub: `${stats.sessions} ${stats.sessions === 1 ? 'session' : 'sessions'}` },
        ]}
      />

      <section className="card p-4 sm:p-5">
        <div className="mb-4 flex flex-wrap items-center justify-between gap-3">
          <h2 className="section-title">Cash and new utang per day</h2>
          <Legend items={[{ color: SERIES.cash, label: 'Cash collected' }, { color: SERIES.utang, label: 'New utang' }]} />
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
                <Bar dataKey="utang" name="New utang" fill={SERIES.utang} radius={[4, 4, 0, 0]} maxBarSize={22} />
              </BarChart>
            </ResponsiveContainer>
          </div>
        )}
      </section>

      <div className="grid gap-6 lg:grid-cols-5">
        <section className="card p-4 sm:p-5 lg:col-span-3">
          <div className="mb-4 flex items-baseline justify-between gap-3">
            <h2 className="section-title">Hours rented per phone</h2>
            <span className="text-xs text-zinc-500">
              {devices.filter((d) => d.status === 'ACTIVE').length} of {devices.length} in use now
            </span>
          </div>
          {stats.usageRows.length === 0 ? (
            <p className="py-10 text-center text-sm text-zinc-500">No rentals in this range yet.</p>
          ) : asTable ? (
            <table className="w-full text-sm">
              <tbody className="divide-y divide-white/[0.06]">
                {stats.usageRows.map((u) => (
                  <tr key={u.label}>
                    <td className="py-2">{u.label}</td>
                    <td className="tabular py-2 text-right">{u.hours} h</td>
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
                  <YAxis type="category" dataKey="label" tick={{ fill: LABEL, fontSize: 12 }} tickLine={false} axisLine={false} width={140} />
                  <Tooltip cursor={{ fill: 'rgba(255,255,255,0.04)' }} content={<HoursTooltip />} />
                  <Bar dataKey="hours" fill={SERIES.cash} radius={[0, 4, 4, 0]} maxBarSize={20}>
                    <LabelList dataKey="hours" position="right" formatter={(v: number) => `${v}h`} style={{ fill: LABEL, fontSize: 12 }} />
                  </Bar>
                </BarChart>
              </ResponsiveContainer>
            </div>
          )}
        </section>

        <section className="card p-4 sm:p-5 lg:col-span-2">
          <h2 className="section-title mb-3">Biggest utang</h2>
          {debtors.length === 0 ? (
            <p className="py-8 text-center text-sm text-zinc-500">Nobody owes anything.</p>
          ) : (
            <ul className="divide-y divide-white/[0.06]">
              {debtors.map((r) => (
                <li key={r.id} className="flex items-center justify-between py-2.5 text-sm">
                  <span className="truncate">{r.name}</span>
                  <span className="tabular font-medium">{formatPeso(r.total_utang)}</span>
                </li>
              ))}
            </ul>
          )}
          <p className="mt-4 border-t border-white/[0.06] pt-3 text-xs text-zinc-500">
            {stats.tests} test {stats.tests === 1 ? 'run' : 'runs'} in this range, not counted.
          </p>
        </section>
      </div>

      <p className="text-xs text-zinc-500">
        Cash collected is paid starts and extensions plus utang payments. New utang is time marked Unpaid. Days follow this
        browser's date.
      </p>
    </div>
  );
}

function Legend({ items }: { items: { color: string; label: string }[] }) {
  return (
    <div className="flex flex-wrap items-center gap-4 text-xs text-zinc-400">
      {items.map((i) => (
        <span key={i.label} className="flex items-center gap-1.5">
          <span className="h-2.5 w-2.5 rounded-sm" style={{ background: i.color }} />
          {i.label}
        </span>
      ))}
    </div>
  );
}

const TIP = 'rounded-md border border-white/10 bg-ink-800 px-3 py-2 text-xs shadow-lg shadow-black/40';

function PesoTooltip({ active, payload, label }: TooltipProps<number, string>) {
  if (!active || !payload?.length) return null;
  return (
    <div className={TIP}>
      <div className="mb-1 text-zinc-400">{label}</div>
      {payload.map((p) => (
        <div key={String(p.dataKey)} className="flex items-center gap-2 text-zinc-300">
          <span className="h-2 w-2 rounded-sm" style={{ background: p.color }} />
          <span className="flex-1 pr-3">{p.name}</span>
          <span className="tabular font-medium text-zinc-50">{formatPeso(Number(p.value))}</span>
        </div>
      ))}
    </div>
  );
}

function HoursTooltip({ active, payload, label }: TooltipProps<number, string>) {
  if (!active || !payload?.length) return null;
  return (
    <div className={TIP}>
      <div className="text-zinc-400">{label}</div>
      <div className="tabular font-medium text-zinc-50">{payload[0].value} hours</div>
    </div>
  );
}

function DayTable({ rows }: { rows: DayRow[] }) {
  return (
    <div className="max-h-72 overflow-y-auto">
      <table className="w-full text-sm">
        <thead className="sticky top-0 bg-ink-850 text-xs text-zinc-500">
          <tr>
            <th className="py-2 text-left font-normal">Day</th>
            <th className="py-2 text-right font-normal">Cash collected</th>
            <th className="py-2 text-right font-normal">New utang</th>
          </tr>
        </thead>
        <tbody className="divide-y divide-white/[0.06]">
          {[...rows].reverse().map((r) => (
            <tr key={r.day}>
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
