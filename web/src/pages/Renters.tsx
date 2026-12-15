import { useState } from 'react';
import { motion } from 'framer-motion';
import { Pencil, Phone, Plus, Search, Trash2, UserRound, Wallet, IdCard } from 'lucide-react';
import { useAdminData } from '../hooks/useAdminData';
import { createRenter, deleteRenter, payUtang, updateRenter } from '../lib/actions';
import { formatPeso } from '../lib/pricing';
import type { Renter } from '../lib/types';
import { ConfirmModal, Empty, Modal, useToast } from '../components/ui';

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
    <div className="space-y-5">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-black tracking-tight">Renters</h1>
          <p className="text-sm text-slate-400">
            {renters.length} profiles · outstanding utang <b className="text-amber-300">{formatPeso(totalUtang)}</b>
          </p>
        </div>
        <button className="btn-primary" onClick={() => setEdit('new')}>
          <Plus size={16} /> New renter
        </button>
      </div>

      <div className="relative">
        <Search size={16} className="absolute left-3 top-1/2 -translate-y-1/2 text-slate-500" />
        <input className="input pl-9" placeholder="Search name, contact, ID notes…" value={q} onChange={(e) => setQ(e.target.value)} />
      </div>

      {filtered.length === 0 ? (
        <Empty icon={<UserRound size={36} />} title={renters.length ? 'No match' : 'No renters yet'}>
          {renters.length ? 'Try another search.' : 'Add the people who rent your phones to track their utang.'}
        </Empty>
      ) : (
        <div className="grid gap-3 md:grid-cols-2 xl:grid-cols-3">
          {filtered.map((r) => (
            <motion.div key={r.id} layout className="card p-4">
              <div className="flex items-start justify-between gap-2">
                <div className="min-w-0">
                  <div className="truncate font-bold">{r.name}</div>
                  {r.contact && (
                    <div className="flex items-center gap-1 text-sm text-slate-400"><Phone size={12} /> {r.contact}</div>
                  )}
                  {r.idNotes && (
                    <div className="mt-0.5 flex items-center gap-1 truncate text-xs text-slate-500"><IdCard size={12} /> {r.idNotes}</div>
                  )}
                </div>
                <div className="text-right">
                  <div className="text-[10px] uppercase tracking-wide text-slate-500">Utang</div>
                  <div className={`tabular text-lg font-black ${r.total_utang > 0 ? 'text-amber-300' : 'text-emerald-300'}`}>
                    {formatPeso(r.total_utang)}
                  </div>
                </div>
              </div>
              {renting.has(r.id) && (
                <div className="mt-2 inline-block rounded-full bg-sky-400/10 px-2 py-0.5 text-[11px] font-semibold text-sky-300">
                  Renting {renting.get(r.id)}
                </div>
              )}
              <div className="mt-3 flex gap-2">
                <button className="btn-warn flex-1" disabled={r.total_utang <= 0} onClick={() => setPay(r)}>
                  <Wallet size={15} /> Pay Utang
                </button>
                <button className="btn-ghost" onClick={() => setEdit(r)} aria-label="Edit"><Pencil size={15} /></button>
                <button className="btn-ghost" onClick={() => setDel(r)} aria-label="Delete"><Trash2 size={15} /></button>
              </div>
            </motion.div>
          ))}
        </div>
      )}

      <RenterForm value={edit} onClose={() => setEdit(null)} />
      <PayUtangModal renter={pay} onClose={() => setPay(null)} />
      <ConfirmModal
        open={!!del}
        danger
        title="Delete renter?"
        body={
          <>
            Delete <b>{del?.name}</b>?{' '}
            {del && del.total_utang > 0 && (
              <span className="text-amber-300">They still owe {formatPeso(del.total_utang)}.</span>
            )}{' '}
            Past events stay in analytics.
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
          <span className="label">Name *</span>
          <input className="input" value={form.name} onChange={(e) => setForm({ ...form, name: e.target.value })} placeholder="Juan Dela Cruz" />
        </label>
        <label className="block">
          <span className="label">Contact</span>
          <input className="input" value={form.contact} onChange={(e) => setForm({ ...form, contact: e.target.value })} placeholder="0917 123 4567 / FB name" />
        </label>
        <label className="block">
          <span className="label">ID notes</span>
          <textarea className="input min-h-20" value={form.idNotes} onChange={(e) => setForm({ ...form, idNotes: e.target.value })} placeholder="School ID #, address, guarantor…" />
        </label>
      </div>
      <div className="mt-6 flex justify-end gap-2">
        <button className="btn-ghost" onClick={onClose}>Cancel</button>
        <button className="btn-primary" disabled={!form.name.trim()} onClick={save}>Save</button>
      </div>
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
    const ok = await run(`Received ${formatPeso(value)} from ${renter.name}`, () => payUtang(renter, value));
    if (ok) onClose();
  };
  return (
    <Modal open={!!renter} onClose={onClose} title={`Pay Utang — ${renter?.name ?? ''}`}>
      <div className="rounded-xl bg-ink-900 p-4">
        <div className="text-xs text-slate-400">Current balance</div>
        <div className="tabular text-3xl font-black text-amber-300">{formatPeso(renter?.total_utang ?? 0)}</div>
      </div>
      <label className="mt-4 block">
        <span className="label">Amount received (₱)</span>
        <input className="input tabular text-lg" type="number" min={0} step="0.5" value={amount} onChange={(e) => setAmount(e.target.value)} />
      </label>
      <div className="mt-2 flex gap-2">
        {[10, 20, 50, 100].map((v) => (
          <button key={v} type="button" className="btn-ghost px-3 py-1.5" onClick={() => setAmount(String(Math.min(v, renter?.total_utang ?? 0)))}>
            ₱{v}
          </button>
        ))}
        <button type="button" className="btn-ghost px-3 py-1.5" onClick={() => setAmount(String(renter?.total_utang ?? 0))}>Full</button>
      </div>
      {renter && valid && (
        <p className="mt-3 text-sm text-slate-400">
          Remaining after payment: <b className="text-white">{formatPeso(renter.total_utang - value)}</b>
        </p>
      )}
      <div className="mt-6 flex justify-end gap-2">
        <button className="btn-ghost" onClick={onClose}>Cancel</button>
        <button className="btn-primary" disabled={!valid} onClick={submit}><Wallet size={16} /> Record payment</button>
      </div>
    </Modal>
  );
}
