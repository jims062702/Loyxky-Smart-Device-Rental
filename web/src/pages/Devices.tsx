import { useMemo, useState, type FormEvent } from 'react';
import { Check, Copy, Eye, EyeOff, Fingerprint, KeyRound, Pencil, Plus, RefreshCw, ShieldAlert, ShieldCheck, Smartphone, Trash2, X } from 'lucide-react';
import { useAdminData } from '../hooks/useAdminData';
import {
  cancelUnlockSetupRequest,
  deleteDevice,
  fetchDevicePins,
  provisionDevice,
  removeUnlockPin,
  requestUnlockSetup,
  updateDeviceMeta,
} from '../lib/actions';
import { MAX_UNLOCK_PINS, type Device } from '../lib/types';
import { ConfirmModal, Empty, Modal, StatusBadge, useToast } from '../components/ui';

const genPassword = () => {
  const chars = 'abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  const arr = new Uint32Array(12);
  crypto.getRandomValues(arr);
  return Array.from(arr, (n) => chars[n % chars.length]).join('');
};

const PROTECTION_LABELS: Record<string, string> = {
  deviceOwner: 'Device Owner',
  userControlDisabled: 'Anti force-stop / clear-data',
  uninstallBlocked: 'Anti-uninstall',
  safeBootBlocked: 'Safe mode blocked',
  factoryResetBlocked: 'Factory reset blocked',
  dateTimeLocked: 'Date/time locked',
  lockTaskAllowed: 'Kiosk lock task',
  exactAlarms: 'Exact alarms',
  batteryUnrestricted: 'Battery unrestricted',
};

export default function Devices() {
  const { devices } = useAdminData();
  const { push, run } = useToast();
  const nextNo = useMemo(() => String(devices.length + 1).padStart(2, '0'), [devices.length]);
  const [form, setForm] = useState({ label: '', email: '', password: genPassword(), model: '' });
  const [busy, setBusy] = useState(false);
  const [created, setCreated] = useState<{ label: string; email: string; password: string } | null>(null);
  const [edit, setEdit] = useState<Device | null>(null);
  const [del, setDel] = useState<Device | null>(null);
  const [copied, setCopied] = useState(false);
  const [setup, setSetup] = useState<Device | null>(null);

  const label = form.label || `Unit ${nextNo}${form.model ? ` - ${form.model}` : ''}`;
  const email = form.email || `unit${nextNo}@loyxky.app`;

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    setBusy(true);
    try {
      await provisionDevice({ label, email, password: form.password, model: form.model });
      setCreated({ label, email, password: form.password });
      setForm({ label: '', email: '', password: genPassword(), model: '' });
      push('success', `${label} provisioned — you are still signed in as admin.`);
    } catch (err) {
      const code = (err as { code?: string }).code ?? '';
      push('error', code.includes('email-already-in-use') ? 'That device email already exists.' : (err as Error).message);
    } finally {
      setBusy(false);
    }
  };

  const copy = async () => {
    if (!created) return;
    await navigator.clipboard.writeText(`LOYXKY unit: ${created.label}\nEmail: ${created.email}\nPassword: ${created.password}`);
    setCopied(true);
    window.setTimeout(() => setCopied(false), 1500);
  };

  return (
    <div className="space-y-6">
      <div>
        <h1 className="text-2xl font-black tracking-tight">Devices</h1>
        <p className="text-sm text-slate-400">Each rental phone has its own account and listens only to its own commands.</p>
      </div>

      <form onSubmit={submit} className="card grid gap-4 p-5 md:grid-cols-2">
        <h2 className="flex items-center gap-2 font-bold md:col-span-2"><Plus size={18} /> Provision a new rental phone</h2>
        <label>
          <span className="label">Model</span>
          <input className="input" value={form.model} onChange={(e) => setForm({ ...form, model: e.target.value })} placeholder="Redmi Note 13" />
        </label>
        <label>
          <span className="label">Display label</span>
          <input className="input" value={form.label} onChange={(e) => setForm({ ...form, label: e.target.value })} placeholder={label} />
        </label>
        <label>
          <span className="label">Device account email</span>
          <input className="input" type="email" value={form.email} onChange={(e) => setForm({ ...form, email: e.target.value })} placeholder={email} />
        </label>
        <label>
          <span className="label">Device account password</span>
          <div className="flex gap-2">
            <input className="input font-mono" value={form.password} minLength={6} required onChange={(e) => setForm({ ...form, password: e.target.value })} />
            <button type="button" className="btn-ghost px-3" onClick={() => setForm({ ...form, password: genPassword() })} aria-label="Generate password">
              <RefreshCw size={16} />
            </button>
          </div>
        </label>
        <div className="flex items-center justify-between gap-3 md:col-span-2">
          <p className="text-xs text-slate-500">
            Created through a secondary Firebase app (<code>SecondaryWorker</code>), so your admin session stays signed in.
          </p>
          <button className="btn-primary shrink-0" disabled={busy}>{busy ? 'Creating…' : 'Create device account'}</button>
        </div>
      </form>

      {created && (
        <div className="card border-emerald-400/30 p-5">
          <div className="flex items-start justify-between gap-3">
            <div>
              <h3 className="font-bold text-emerald-300">Sign in on the phone with:</h3>
              <dl className="mt-2 grid grid-cols-[auto,1fr] gap-x-4 gap-y-1 font-mono text-sm">
                <dt className="text-slate-500">Unit</dt><dd>{created.label}</dd>
                <dt className="text-slate-500">Email</dt><dd>{created.email}</dd>
                <dt className="text-slate-500">Password</dt><dd>{created.password}</dd>
              </dl>
              <p className="mt-2 text-xs text-slate-500">Save this password now; it is not stored anywhere else.</p>
            </div>
            <button className="btn-ghost" onClick={copy}>{copied ? <Check size={16} /> : <Copy size={16} />} Copy</button>
          </div>
        </div>
      )}

      {devices.length === 0 ? (
        <Empty icon={<Smartphone size={36} />} title="No devices provisioned" />
      ) : (
        <div className="grid gap-3 lg:grid-cols-2">
          {devices.map((d) => {
            const prot = Object.entries(d.protections ?? {});
            return (
              <div key={d.id} className="card p-4">
                <div className="flex items-start justify-between gap-3">
                  <div className="min-w-0">
                    <div className="truncate font-bold">{d.label}</div>
                    <div className="truncate font-mono text-xs text-slate-500">{d.email}</div>
                    <div className="mt-1 text-xs text-slate-500">
                      {d.platform ? `${d.platform}${d.appVersion ? ` · v${d.appVersion}` : ''}` : 'never signed in'}
                    </div>
                  </div>
                  <div className="flex flex-col items-end gap-2">
                    <StatusBadge label={d.status} />
                    {d.platform === 'android' &&
                      (d.deviceOwner ? (
                        <span className="flex items-center gap-1 text-xs text-emerald-300"><ShieldCheck size={13} /> Device Owner</span>
                      ) : (
                        <span className="flex items-center gap-1 text-xs text-amber-300"><ShieldAlert size={13} /> Not Device Owner</span>
                      ))}
                  </div>
                </div>
                {prot.length > 0 && (
                  <div className="mt-3 flex flex-wrap gap-1.5">
                    {prot.map(([k, ok]) => (
                      <span
                        key={k}
                        className={`rounded-full px-2 py-0.5 text-[10px] font-semibold ${
                          ok ? 'bg-emerald-400/10 text-emerald-300' : 'bg-red-500/10 text-red-300'
                        }`}
                      >
                        {ok ? '✓' : '✗'} {PROTECTION_LABELS[k] ?? k}
                      </span>
                    ))}
                  </div>
                )}
                <OwnerUnlockRow device={d} onSetup={() => setSetup(d)} />
                <div className="mt-3 flex justify-end gap-2">
                  <button className="btn-ghost px-3 py-1.5" onClick={() => setEdit(d)}><Pencil size={14} /> Edit</button>
                  <button className="btn-ghost px-3 py-1.5" disabled={d.status !== 'AVAILABLE'} onClick={() => setDel(d)}>
                    <Trash2 size={14} /> Remove
                  </button>
                </div>
              </div>
            );
          })}
        </div>
      )}

      <EditDevice device={edit} onClose={() => setEdit(null)} />
      <SetupUnlockModal device={setup} onClose={() => setSetup(null)} />
      <ConfirmModal
        open={!!del}
        danger
        title="Remove device?"
        body={
          <>
            Removes <b>{del?.label}</b> from LOYXKY. The phone loses access immediately. Delete its login
            ({del?.email}) in Firebase Console → Authentication if you will not reuse it.
          </>
        }
        confirmLabel="Remove"
        onConfirm={() => del && run(`Removed ${del.label}`, () => deleteDevice(del.id))}
        onClose={() => setDel(null)}
      />
    </div>
  );
}

function EditDevice({ device, onClose }: { device: Device | null; onClose: () => void }) {
  const { run } = useToast();
  const [form, setForm] = useState({ label: '', model: '', notes: '' });
  const [id, setId] = useState<string | null>(null);
  if ((device?.id ?? null) !== id) {
    setId(device?.id ?? null);
    setForm({ label: device?.label ?? '', model: device?.model ?? '', notes: device?.notes ?? '' });
  }
  return (
    <Modal open={!!device} onClose={onClose} title="Edit device">
      <div className="space-y-4">
        <label className="block"><span className="label">Label</span><input className="input" value={form.label} onChange={(e) => setForm({ ...form, label: e.target.value })} /></label>
        <label className="block"><span className="label">Model</span><input className="input" value={form.model} onChange={(e) => setForm({ ...form, model: e.target.value })} /></label>
        <label className="block"><span className="label">Notes</span><textarea className="input min-h-20" value={form.notes} onChange={(e) => setForm({ ...form, notes: e.target.value })} /></label>
      </div>
      <div className="mt-6 flex justify-end gap-2">
        <button className="btn-ghost" onClick={onClose}>Cancel</button>
        <button
          className="btn-primary"
          disabled={!form.label.trim()}
          onClick={async () => {
            if (device && (await run('Device updated', () => updateDeviceMeta(device.id, form)))) onClose();
          }}
        >
          Save
        </button>
      </div>
    </Modal>
  );
}

// ---------------------------------------------------------------- Owner Unlock (per phone)

/** The owner PINs of one rental phone: any of them unlocks it and signs it out. */
function OwnerUnlockRow({ device: d, onSetup }: { device: Device; onSetup: () => void }) {
  const { run, push } = useToast();
  const [plain, setPlain] = useState<Record<string, string> | null>(null);
  const [loading, setLoading] = useState(false);
  const [removing, setRemoving] = useState<{ id: string; label: string } | null>(null);
  const requested = d.unlockSetup?.status === 'REQUESTED';
  const pins = Object.entries(d.unlockPins ?? {}).sort(
    ([, a], [, b]) => (a.createdAt?.toMillis() ?? Infinity) - (b.createdAt?.toMillis() ?? Infinity),
  );
  const full = pins.length >= MAX_UNLOCK_PINS;

  const toggleReveal = async () => {
    if (plain) return setPlain(null);
    setLoading(true);
    try {
      setPlain(await fetchDevicePins(d.id));
    } catch (err) {
      push('error', (err as Error).message);
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="mt-3 rounded-xl border border-white/10 bg-white/[0.03] p-3">
      <div className="flex items-center justify-between gap-2">
        <div className="flex items-center gap-1.5 text-sm font-semibold">
          <KeyRound size={14} className="text-brand-300" /> Owner PINs
          <span className="tabular text-xs font-normal text-slate-500">
            {pins.length}/{MAX_UNLOCK_PINS}
          </span>
        </div>
        {pins.length > 0 && (
          <button
            className="flex items-center gap-1 text-xs text-slate-400 hover:text-white"
            onClick={toggleReveal}
            disabled={loading}
          >
            {plain ? <EyeOff size={14} /> : <Eye size={14} />} {plain ? 'Hide' : 'Show'}
          </button>
        )}
      </div>

      {pins.length === 0 ? (
        <p className="mt-1 text-xs text-amber-300">None yet: only the master PIN can unlock this unit.</p>
      ) : (
        <ul className="mt-2 divide-y divide-white/5">
          {pins.map(([id, p]) => (
            <li key={id} className="flex items-center gap-2 py-1.5 text-sm">
              <span className="min-w-0 flex-1 truncate">{p.label || 'PIN'}</span>
              <span className="tabular font-mono tracking-[0.3em]">{plain ? plain[id] || '—' : '••••'}</span>
              <button
                className="rounded p-1 text-slate-500 hover:bg-white/5 hover:text-red-300"
                onClick={() => setRemoving({ id, label: p.label || 'PIN' })}
                aria-label={`Remove ${p.label || 'PIN'}`}
              >
                <Trash2 size={14} />
              </button>
            </li>
          ))}
        </ul>
      )}

      {requested && (
        <p className="mt-2 text-xs text-sky-300">
          Adding "{d.unlockSetup?.label || 'Owner'}": open LOYXKY on this phone and type the PIN there.
        </p>
      )}

      <div className="mt-2 flex justify-end gap-2">
        {requested && (
          <button className="btn-ghost px-3 py-1.5" onClick={() => run('Request cancelled', () => cancelUnlockSetupRequest(d))}>
            <X size={14} /> Cancel request
          </button>
        )}
        <button
          className="btn-ghost px-3 py-1.5"
          disabled={d.status !== 'AVAILABLE' || requested || full}
          title={
            d.status !== 'AVAILABLE'
              ? 'Only while the unit is Available (not rented)'
              : full
                ? `At most ${MAX_UNLOCK_PINS} PINs per unit`
                : undefined
          }
          onClick={onSetup}
        >
          <Plus size={14} /> Add PIN
        </button>
      </div>

      <ConfirmModal
        open={!!removing}
        danger
        title="Remove this PIN?"
        body={
          <>
            <b>{removing?.label}</b> will no longer unlock <b>{d.label}</b>. The phone drops it the next time it is online.
            {pins.length === 1 && ' This is the last PIN: only the master PIN will unlock this unit.'}
          </>
        }
        confirmLabel="Remove PIN"
        onConfirm={() => removing && run(`Removed PIN "${removing.label}"`, () => removeUnlockPin(d, removing.id))}
        onClose={() => setRemoving(null)}
      />
    </div>
  );
}

/** Name the new PIN, pick the method, then send the request to that phone. */
function SetupUnlockModal({ device, onClose }: { device: Device | null; onClose: () => void }) {
  const { run } = useToast();
  const count = device ? Object.keys(device.unlockPins ?? {}).length : 0;
  const [label, setLabel] = useState('');
  const [forId, setForId] = useState<string | null>(null);
  if ((device?.id ?? null) !== forId) {
    setForId(device?.id ?? null);
    setLabel(count === 0 ? 'Owner' : `Staff ${count}`);
  }
  return (
    <Modal open={!!device} onClose={onClose} title={`Add owner PIN · ${device?.label ?? ''}`}>
      <p className="text-sm text-slate-400">
        A unit can have several owner PINs (for example you and each staff member). Any of them unlocks the phone when it is
        locked or out of time, and is required to sign the unit out. You type the PIN on the rental phone itself, so it
        must be signed in to its device account.
      </p>
      <label className="mt-4 block">
        <span className="label">Name for this PIN</span>
        <input className="input" value={label} maxLength={24} onChange={(e) => setLabel(e.target.value)} placeholder="Staff - Ana" />
      </label>
      <div className="mt-4 grid gap-3 sm:grid-cols-2">
        <button
          className="card flex flex-col items-start gap-1 border-brand-400/40 p-4 text-left hover:bg-white/5 disabled:opacity-50"
          disabled={!label.trim()}
          onClick={async () => {
            if (device && (await run(`Sent to ${device.label}: type the PIN on the phone`, () => requestUnlockSetup(device, label))))
              onClose();
          }}
        >
          <KeyRound className="text-brand-300" />
          <span className="font-bold">PIN</span>
          <span className="text-xs text-slate-400">4–8 digits, typed by you on the rental phone. Works offline.</span>
        </button>
        <div className="card flex cursor-not-allowed flex-col items-start gap-1 p-4 opacity-50" aria-disabled="true">
          <Fingerprint className="text-slate-400" />
          <span className="font-bold">Fingerprint</span>
          <span className="text-xs text-slate-400">
            Not available on rental phones: Android only keeps fingerprints while a system screen lock is set, and that would
            lock the renter out of the phone.
          </span>
        </div>
      </div>
      <p className="mt-4 text-xs text-slate-500">The master PIN (Settings) still unlocks every unit as a backup.</p>
    </Modal>
  );
}
