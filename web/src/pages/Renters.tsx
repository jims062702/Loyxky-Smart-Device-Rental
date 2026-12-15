import { useState } from 'react';
import { Pencil, Plus, Search, Trash2 } from 'lucide-react';
import { useAdminData } from '../hooks/useAdminData';
import { createRenter, deleteRenter, payUtang, updateRenter } from '../lib/actions';
import { formatPeso } from '../lib/pricing';
import type { Renter } from '../lib/types';
import { ConfirmModal, Dot, Empty, Modal, ModalActions, PageHeader, useToast } from '../components/ui';

export default function Renters() {
  const { renters, devices } = useAdminData();
  const { run } = useToast();
  const [q, setQ] = useState('');
  const [edit, setEdit] = useState<Renter | 'new' | null>(null);
  const [pay, setPay] = useState<Renter | null>(null);
  const [del, setDel] = useState<Renter | null>(null);

  const filtered = renters.filter((r) =>
    `${r.name} ${r.contact} ${r.idNotes}`.toLowerCase().includes(q.toLowerCase()),
  );
  const totalUtang = renters.reduce((s, r) => s + (r.total_utang || 0), 0);
  const renting = new Map(devices.filter((d) => d.renterId && d.status !== 'AVAILABLE').map((d) => [d.renterId!, d.label]));

  return (
    <div className="space-y-6">
      <PageHeader
        title="Renters"
        sub={`${renters.length} ${renters.length === 1 ? 'renter' : 'renters'} · ${formatPeso(totalUtang)} unpaid`}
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
          {renters.length ? null : 'Add the people who rent your phones so you can track what they owe.'}
        </Empty>
      ) : (
        <div className="card overflow-hidden">
          <div className="hidden grid-cols-[minmax(0,2fr)_minmax(0,1.5fr)_minmax(0,1fr)_7rem_auto] gap-4 border-b border-white/[0.08] px-4 py-2 text-xs text-zinc-500 md:grid">
            <span>Name</span>
            <span>Contact</span>
            <span>Status</span>
            <span className="text-right">Utang</span>
            <span className="w-[8.5rem]" />
          </div>
          <ul className="divide-y divide-white/[0.06]">
            {filtered.map((r) => (
              <li
                key={r.id}
                className="grid grid-cols-[minmax(0,1fr)_auto] items-center gap-x-4 gap-y-1 px-4 py-3 md:grid-cols-[minmax(0,2fr)_minmax(0,1.5fr)_minmax(0,1fr)_7rem_auto]"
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
                    {r.idNotes && <div className="truncate text-xs text-zinc-500">{r.idNotes}</div>}
                  </div>
                </div>
                <div className="hidden truncate text-sm text-zinc-400 md:block">{r.contact || '—'}</div>
                <div className="hidden text-sm md:block">
                  {renting.has(r.id) ? (
                    <span className="inline-flex items-center gap-1.5 text-zinc-300">
                      <Dot className="bg-sky-400" /> {renting.get(r.id)}
                    </span>
                  ) : (
                    <span className="text-zinc-600">—</span>
                  )}
                </div>
                <div className={`tabular text-right text-sm font-medium ${r.total_utang > 0 ? 'text-amber-300' : 'text-zinc-500'}`}>
                  {formatPeso(r.total_utang)}
                </div>
                <div className="col-span-2 flex justify-end gap-1.5 md:col-span-1">
                  <button className="btn-ghost btn-sm" disabled={r.total_utang <= 0} onClick={() => setPay(r)}>
                    Record payment
                  </button>
                  <button className="btn-icon h-8 w-8" onClick={() => setEdit(r)} aria-label={`Edit ${r.name}`}>
                    <Pencil size={14} />
                  </button>
                  <button className="btn-icon h-8 w-8" onClick={() => setDel(r)} aria-label={`Delete ${r.name}`}>
                    <Trash2 size={14} />
                  </button>
                </div>
              </li>
            ))}
          </ul>
        </div>
      )}

      <RenterForm value={edit} onClose={() => setEdit(null)} />
      <PayUtangModal renter={pay} onClose={() => setPay(null)} />
      <ConfirmModal
        open={!!del}
        danger
        title="Delete this renter?"
        body={
          <>
            <b>{del?.name}</b> will be removed.{' '}
            {del && del.total_utang > 0 && <>They still owe <b>{formatPeso(del.total_utang)}</b>. </>}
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
