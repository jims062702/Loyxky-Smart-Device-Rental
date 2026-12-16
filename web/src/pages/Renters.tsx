import { useState } from 'react';
import { Pencil, Play, Plus, Search, Trash2 } from 'lucide-react';
import { useAdminData } from '../hooks/useAdminData';
import { useNow } from '../hooks/useNow';
import { addRenterTime, createRenter, deleteRenter, payUtang, phoneOfRenter, savedSecondsOf, updateRenter } from '../lib/actions';
import { liveRemaining, needsAttention } from '../lib/live';
import { formatClock, formatDuration, formatPeso, priceFor } from '../lib/pricing';
import type { Device, Renter } from '../lib/types';
import { useDeviceActions } from '../components/DeviceActions';
import { ConfirmModal, Dot, DurationPicker, Empty, Modal, ModalActions, PageHeader, PaidToggle, useToast } from '../components/ui';

// One grid for the header and every row, so the columns line up (the actions column has a fixed width).
const COLS = 'grid-cols-[minmax(0,1.3fr)_minmax(0,1fr)_6rem_22rem]';
const LG_COLS = 'lg:grid-cols-[minmax(0,1.3fr)_minmax(0,1fr)_6rem_22rem]';

/** Time left on the phone a renter is using (0 once it is up). */
const leftOn = (d: Device, now: number) => (needsAttention(d, now) ? 0 : liveRemaining(d, now));

export default function Renters() {
  const { renters, devices } = useAdminData();
  const { run } = useToast();
  const a = useDeviceActions();
  const now = useNow(1000);
  const [q, setQ] = useState('');
  const [edit, setEdit] = useState<Renter | 'new' | null>(null);
  const [pay, setPay] = useState<Renter | null>(null);
  const [addTime, setAddTime] = useState<Renter | null>(null);
  const [del, setDel] = useState<Renter | null>(null);

  const filtered = renters.filter((r) =>
    `${r.name} ${r.contact} ${r.idNotes}`.toLowerCase().includes(q.toLowerCase()),
  );
  const totalUtang = renters.reduce((s, r) => s + (r.total_utang || 0), 0);
  const totalSaved = renters.reduce((s, r) => s + savedSecondsOf(r), 0);

  return (
    <div className="space-y-6">
      <PageHeader
        title="Renters"
        sub={`${renters.length} ${renters.length === 1 ? 'renter' : 'renters'} · ${formatPeso(totalUtang)} unpaid${
          totalSaved > 0 ? ` · ${formatDuration(totalSaved)} saved time` : ''
        }`}
        actions={
          <button className="btn-primary" onClick={() => setEdit('new')}>
            <Plus size={16} /> New renter
          </button>
        }
      />

      {renters.length > 0 && (
        <div className="relative max-w-sm">
          <Search size={15} className="absolute left-3 top-1/2 -translate-y-1/2 text-zinc-500" />
          <input className="input pl-9" name="search" type="search" aria-label="Search renters" placeholder="Search" value={q} onChange={(e) => setQ(e.target.value)} />
        </div>
      )}

      {filtered.length === 0 ? (
        <Empty title={renters.length ? 'No renters match your search' : 'No renters yet'}>
          {renters.length ? null : 'Add the people who rent your phones to keep their unused time and track what they owe.'}
        </Empty>
      ) : (
        <div className="card overflow-hidden">
          <div className={`hidden ${COLS} gap-4 border-b border-white/[0.08] px-4 py-2 text-xs text-zinc-500 lg:grid`}>
            <span>Name</span>
            <span>Time</span>
            <span className="text-right">Utang</span>
            <span />
          </div>
          <ul className="divide-y divide-white/[0.06]">
            {filtered.map((r) => {
              const phone = phoneOfRenter(devices, r.id);
              const saved = savedSecondsOf(r);
              return (
              <li
                key={r.id}
                className={`grid grid-cols-[minmax(0,1fr)_auto] items-center gap-x-4 gap-y-1 px-4 py-3 ${LG_COLS}`}
              >
                <div className="flex min-w-0 items-center gap-3">
                  <div className="grid h-8 w-8 shrink-0 place-items-center rounded-full bg-white/[0.06] text-[12px] font-semibold text-zinc-300 ring-1 ring-inset ring-white/[0.08]">
                    {r.name
                      .split(/\s+/)
                      .filter(Boolean)
                      .slice(0, 2)
                      .map((w) => w[0]?.toUpperCase())
                      .join('')}
                  </div>
                  <div className="min-w-0">
                    <div className="truncate text-sm font-medium text-white">{r.name}</div>
                    {(r.contact || r.idNotes) && (
                      <div className="truncate text-xs text-zinc-500">{[r.contact, r.idNotes].filter(Boolean).join(' · ')}</div>
                    )}
                    {/* Small screens: where their time is, in one line. */}
                    <div className="tabular truncate text-xs lg:hidden">
                      {phone ? (
                        <span className="text-sky-300">On {phone.label} · {formatClock(leftOn(phone, now))} left</span>
                      ) : saved > 0 ? (
                        <span className="text-sky-300">{formatClock(saved)} saved</span>
                      ) : null}
                    </div>
                  </div>
                </div>
                {/* Where their time is: on a phone now, or saved for the next rental. */}
                <div className="hidden min-w-0 text-sm lg:block">
                  {phone ? (
                    <span className="flex min-w-0 items-center gap-1.5 text-zinc-300">
                      <Dot className="bg-sky-400" />
                      <span className="truncate">On {phone.label}</span>
                      <span className="tabular shrink-0 text-sky-300">{formatClock(leftOn(phone, now))}</span>
                    </span>
                  ) : saved > 0 ? (
                    <span className="flex items-center gap-1.5">
                      <span className="tabular font-medium text-sky-300">{formatClock(saved)}</span>
                      <span className="text-zinc-500">saved</span>
                    </span>
                  ) : (
                    <span className="text-zinc-600">—</span>
                  )}
                </div>
                <div className={`tabular text-right text-sm font-medium ${r.total_utang > 0 ? 'text-amber-300' : 'text-zinc-500'}`}>
                  {formatPeso(r.total_utang)}
                </div>
                <div className="col-span-2 flex flex-wrap justify-end gap-1.5 lg:col-span-1">
                  <button className="btn-ghost btn-sm" onClick={() => setAddTime(r)}>
                    <Plus size={14} /> Add time
                  </button>
                  {r.total_utang > 0 && (
                    <button className="btn-ghost btn-sm" onClick={() => setPay(r)}>
                      Record payment
                    </button>
                  )}
                  <button
                    className="btn-icon h-8 w-8"
                    disabled={!!phone}
                    onClick={() => a.openStart(undefined, r)}
                    aria-label={`Start a session for ${r.name}`}
                    title={phone ? `${r.name} is on ${phone.label} now` : 'Start session'}
                  >
                    <Play size={14} />
                  </button>
                  <button className="btn-icon h-8 w-8" onClick={() => setEdit(r)} aria-label={`Edit ${r.name}`}>
                    <Pencil size={14} />
                  </button>
                  <button className="btn-icon h-8 w-8" onClick={() => setDel(r)} aria-label={`Delete ${r.name}`}>
                    <Trash2 size={14} />
                  </button>
                </div>
              </li>
              );
            })}
          </ul>
        </div>
      )}

      <RenterForm value={edit} onClose={() => setEdit(null)} />
      <PayUtangModal renter={pay} onClose={() => setPay(null)} />
      <AddTimeModal renter={addTime} onClose={() => setAddTime(null)} />
      <ConfirmModal
        open={!!del}
        danger
        title="Delete this renter?"
        body={
          <>
            <b>{del?.name}</b> will be removed.{' '}
            {del && del.total_utang > 0 && <>They still owe <b>{formatPeso(del.total_utang)}</b>. </>}
            {del && savedSecondsOf(del) > 0 && <>Their <b>{formatClock(savedSecondsOf(del))}</b> saved time is lost. </>}
            Past rentals stay in Analytics.
          </>
        }
        confirmLabel="Delete"
        onConfirm={() => del && run(`Deleted ${del.name}`, () => deleteRenter(del.id))}
        onClose={() => setDel(null)}
      />
    </div>
  );
}

function RenterForm({ value, onClose }: { value: Renter | 'new' | null; onClose: () => void }) {
  const { run } = useToast();
  const existing = value && value !== 'new' ? value : null;
  const [form, setForm] = useState({ name: '', contact: '', idNotes: '' });
  const [key, setKey] = useState<string | null>(null);
  const k = value ? (existing?.id ?? 'new') : null;
  if (k !== key) {
    setKey(k);
    setForm({ name: existing?.name ?? '', contact: existing?.contact ?? '', idNotes: existing?.idNotes ?? '' });
  }
  const save = async () => {
    if (!form.name.trim()) return;
    const ok = await run(existing ? 'Renter updated' : `Added ${form.name}`, () =>
      existing ? updateRenter(existing.id, form) : createRenter(form),
    );
    if (ok) onClose();
  };
  return (
    <Modal open={!!value} onClose={onClose} title={existing ? 'Edit renter' : 'New renter'}>
      <div className="space-y-4">
        <label className="block">
          <span className="label">Name</span>
          <input className="input" name="name" value={form.name} onChange={(e) => setForm({ ...form, name: e.target.value })} placeholder="Juan Dela Cruz" />
        </label>
        <label className="block">
          <span className="label">Contact</span>
          <input className="input" name="contact" value={form.contact} onChange={(e) => setForm({ ...form, contact: e.target.value })} placeholder="0917 123 4567 / FB name" />
        </label>
        <label className="block">
          <span className="label">Notes</span>
          <textarea className="input min-h-20" name="idNotes" value={form.idNotes} onChange={(e) => setForm({ ...form, idNotes: e.target.value })} placeholder="School ID #, address, guarantor…" />
        </label>
      </div>
      <ModalActions>
        <button className="btn-ghost" onClick={onClose}>Cancel</button>
        <button className="btn-primary" disabled={!form.name.trim()} onClick={save}>Save</button>
      </ModalActions>
    </Modal>
  );
}

function PayUtangModal({ renter, onClose }: { renter: Renter | null; onClose: () => void }) {
  const { run } = useToast();
  const [amount, setAmount] = useState('');
  const [id, setId] = useState<string | null>(null);
  if ((renter?.id ?? null) !== id) {
    setId(renter?.id ?? null);
    setAmount(renter ? String(renter.total_utang) : '');
  }
  const value = Number(amount);
  const valid = renter && value > 0 && value <= renter.total_utang;
  const submit = async () => {
    if (!renter || !valid) return;
    const ok = await run(`Recorded ${formatPeso(value)} from ${renter.name}`, () => payUtang(renter, value));
    if (ok) onClose();
  };
  return (
    <Modal
      open={!!renter}
      onClose={onClose}
      title={`Record payment · ${renter?.name ?? ''}`}
      description={<>Owes <span className="tabular text-amber-300">{formatPeso(renter?.total_utang ?? 0)}</span></>}
    >
      <label className="block">
        <span className="label">Amount received (₱)</span>
        <input className="input tabular" name="amount" type="number" min={0} step="0.5" value={amount} onChange={(e) => setAmount(e.target.value)} />
      </label>
      <div className="mt-2 flex gap-1.5">
        {[10, 20, 50, 100].map((v) => (
          <button key={v} type="button" className="btn-ghost btn-sm" onClick={() => setAmount(String(Math.min(v, renter?.total_utang ?? 0)))}>
            ₱{v}
          </button>
        ))}
        <button type="button" className="btn-ghost btn-sm" onClick={() => setAmount(String(renter?.total_utang ?? 0))}>Full amount</button>
      </div>
      {renter && valid && (
        <p className="mt-3 text-sm text-zinc-500">
          Still owes after this: <span className="tabular text-zinc-100">{formatPeso(renter.total_utang - value)}</span>
        </p>
      )}
      <ModalActions>
        <button className="btn-ghost" onClick={onClose}>Cancel</button>
        <button className="btn-primary" disabled={!valid} onClick={submit}>Record payment</button>
      </ModalActions>
    </Modal>
  );
}

// ---------------------------------------------------------------- add time

/**
 * Adds time to a renter, paid or as utang. Saved for their next rental, or, if they are using a phone
 * right now, put straight onto that phone.
 */
function AddTimeModal({ renter, onClose }: { renter: Renter | null; onClose: () => void }) {
  const { devices } = useAdminData();
  const { run } = useToast();
  const now = useNow(1000);
  const [seconds, setSeconds] = useState(3600);
  const [paid, setPaid] = useState(true);
  const [busy, setBusy] = useState(false);
  const [id, setId] = useState<string | null>(null);
  if ((renter?.id ?? null) !== id) {
    setId(renter?.id ?? null);
    setSeconds(3600);
    setPaid(true);
  }
  const phone = renter ? phoneOfRenter(devices, renter.id) : null;
  const saved = savedSecondsOf(renter);
  const amount = priceFor(seconds);
  const timeUp = phone ? needsAttention(phone, now) : false;
  const before = phone ? leftOn(phone, now) : saved;
  const name = renter?.name ?? '';

  const submit = async () => {
    if (!renter || seconds < 60) return;
    setBusy(true);
    const ok = await run(
      phone ? `Added ${formatDuration(seconds)} to ${phone.label} for ${name}` : `Saved ${formatDuration(seconds)} for ${name}`,
      () => addRenterTime(renter, seconds, paid, phone),
    );
    setBusy(false);
    if (ok) onClose();
  };

  return (
    <Modal
      open={!!renter}
      onClose={onClose}
      title={`Add time · ${name}`}
      description={
        phone
          ? timeUp
            ? `${name}'s time on ${phone.label} is up. Adding time unlocks it and the same session continues.`
            : `${name} is using ${phone.label} now, so the time goes straight onto that phone.`
          : 'Saved for their next rental. It goes onto the phone when you start a session for them.'
      }
    >
      <dl className="mb-5 grid grid-cols-2 divide-x divide-white/[0.08] rounded-md border border-white/[0.08] bg-ink-900 text-sm">
        <div className="px-3 py-2">
          <dt className="text-xs text-zinc-500">{phone ? `Left on ${phone.label}` : 'Saved time'}</dt>
          <dd className="tabular font-medium text-sky-300">{formatClock(before)}</dd>
        </div>
        <div className="px-3 py-2">
          <dt className="text-xs text-zinc-500">Utang</dt>
          <dd className={`tabular font-medium ${renter && renter.total_utang > 0 ? 'text-amber-300' : ''}`}>
            {formatPeso(renter?.total_utang ?? 0)}
          </dd>
        </div>
      </dl>
      <span className="label">Add</span>
      <DurationPicker seconds={seconds} onChange={setSeconds} />
      <div className="mt-4">
        <span className="label">Payment</span>
        <PaidToggle paid={paid} onChange={setPaid} />
      </div>
      <div className="mt-4 rounded-md border border-white/[0.08] bg-ink-900 px-3 py-2.5 text-sm">
        <SumRow k={phone ? `${phone.label} after` : 'Saved time after'} v={formatClock(before + seconds)} />
        {renter && !paid && amount > 0 && <SumRow k="New utang balance" v={formatPeso(renter.total_utang + amount)} warn />}
      </div>
      <ModalActions>
        <button className="btn-ghost" onClick={onClose}>Cancel</button>
        <button className="btn-primary" disabled={seconds < 60 || busy} onClick={submit}>
          Add {formatDuration(seconds)} · {formatPeso(amount)}
        </button>
      </ModalActions>
    </Modal>
  );
}

function SumRow({ k, v, warn }: { k: string; v: string; warn?: boolean }) {
  return (
    <div className="flex items-center justify-between py-0.5">
      <span className="text-zinc-500">{k}</span>
      <span className={`tabular font-medium ${warn ? 'text-amber-300' : 'text-zinc-100'}`}>{v}</span>
    </div>
  );
}
