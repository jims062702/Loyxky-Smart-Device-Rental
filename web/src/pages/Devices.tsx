import { useEffect, useState, type FormEvent } from 'react';
import { useSearchParams } from 'react-router-dom';
import { QRCodeSVG } from 'qrcode.react';
import { motion } from 'framer-motion';
import { Check, Copy, Eye, EyeOff, Fingerprint, KeyRound, Pencil, Plus, QrCode, RefreshCw, Smartphone, Trash2 } from 'lucide-react';
import { useAdminData } from '../hooks/useAdminData';
import { useNow } from '../hooks/useNow';
import {
  cancelUnlockSetupRequest,
  deleteDevice,
  fetchDeviceLogin,
  fetchDevicePins,
  loginQrPayload,
  provisionDevice,
  removeUnlockPin,
  requestUnlockSetup,
  saveDeviceLogin,
  updateDeviceMeta,
  type DeviceLogin,
} from '../lib/actions';
import { MAX_UNLOCK_PINS, type Device } from '../lib/types';
import { ago } from '../components/DeviceCard';
import { ConfirmModal, Empty, Modal, ModalActions, PageHeader, PasswordInput, rise, StatusBadge, useToast } from '../components/ui';

const genPassword = () => {
  const chars = 'abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  const arr = new Uint32Array(12);
  crypto.getRandomValues(arr);
  return Array.from(arr, (n) => chars[n % chars.length]).join('');
};

const PROTECTION_LABELS: Record<string, string> = {
  deviceOwner: 'Device Owner',
  deviceAdmin: 'Device admin (no force stop / clear storage)',
  overlay: 'Lock screen covers other apps',
  userControlDisabled: 'Force-stop / clear data blocked',
  appsControlLocked: 'App settings locked (clear cache blocked)',
  uninstallBlocked: 'Uninstall blocked',
  safeBootBlocked: 'Safe mode blocked',
  factoryResetBlocked: 'Factory reset blocked',
  dateTimeLocked: 'Clock locked',
  lockTaskAllowed: 'Kiosk lock',
  exactAlarms: 'Exact alarms',
  batteryUnrestricted: 'Battery unrestricted',
};

export default function Devices() {
  const { devices } = useAdminData();
  const { run } = useToast();
  const now = useNow(30_000);
  const [params, setParams] = useSearchParams();
  const [adding, setAdding] = useState(params.get('add') === '1');
  const [qrFor, setQrFor] = useState<Device | null>(null);
  const [edit, setEdit] = useState<Device | null>(null);
  const [del, setDel] = useState<Device | null>(null);
  const [addPinFor, setAddPinFor] = useState<Device | null>(null);

  return (
    <div className="space-y-6">
      <PageHeader
        title="Devices"
        sub={`${devices.length} ${devices.length === 1 ? 'phone' : 'phones'}`}
        actions={
          <button className="btn-primary" onClick={() => setAdding(true)}>
            <Plus size={16} /> Add phone
          </button>
        }
      />

      {devices.length === 0 ? (
        <Empty title="No phones yet">Add a phone, then scan its QR code with the LOYXKY app on that phone to sign it in.</Empty>
      ) : (
        <div className="grid gap-4 lg:grid-cols-2">
          {devices.map((d, i) => {
            const prot = Object.entries(d.protections ?? {});
            const off = prot.filter(([, ok]) => !ok).map(([k]) => PROTECTION_LABELS[k] ?? k);
            return (
              <motion.div {...rise(i)} key={d.id} className="card flex flex-col overflow-hidden">
                <div className="flex items-start gap-3 p-5">
                  <div className="icon-tile h-10 w-10">
                    <Smartphone size={18} strokeWidth={1.7} />
                  </div>
                  <div className="min-w-0 flex-1 pt-0.5">
                    <div className="truncate text-[15px] font-semibold tracking-[-0.01em] text-white">{d.label}</div>
                    <div className="truncate text-xs text-zinc-500">
                      {d.email}
                      {d.model ? ` · ${d.model}` : ''}
                    </div>
                  </div>
                  <StatusBadge label={d.status} />
                </div>

                <dl className="grid grid-cols-2 gap-x-4 gap-y-2 border-t border-white/[0.06] px-4 py-3 text-xs">
                  <div>
                    <dt className="text-zinc-500">Last seen</dt>
                    <dd className="text-zinc-200">{d.lastSyncAt ? ago(d.lastSyncAt.toMillis(), now) : 'Not signed in yet'}</dd>
                  </div>
                  <div>
                    <dt className="text-zinc-500">Protection</dt>
                    <dd className="text-zinc-200" title={off.length ? `Off: ${off.join(', ')}` : undefined}>
                      {d.platform === 'web' ? (
                        'Browser (soft lock)'
                      ) : !d.platform ? (
                        '—'
                      ) : !d.deviceOwner ? (
                        <span className="text-amber-300">Not Device Owner</span>
                      ) : off.length ? (
                        <span className="text-amber-300">
                          {off.length} of {prot.length} off
                        </span>
                      ) : (
                        'All on'
                      )}
                    </dd>
                  </div>
                </dl>

                <OwnerPins device={d} onAdd={() => setAddPinFor(d)} />

                <div className="mt-auto flex items-center gap-2 border-t border-white/[0.06] px-5 py-3.5">
                  <button className="btn-ghost btn-sm" onClick={() => setQrFor(d)}>
                    <QrCode size={14} /> Sign-in QR
                  </button>
                  <div className="ml-auto flex gap-1.5">
                    <button className="btn-icon h-8 w-8" onClick={() => setEdit(d)} aria-label={`Edit ${d.label}`}>
                      <Pencil size={14} />
                    </button>
                    <button
                      className="btn-icon h-8 w-8"
                      disabled={d.status !== 'AVAILABLE'}
                      title={d.status !== 'AVAILABLE' ? 'Only while the phone is not rented' : undefined}
                      onClick={() => setDel(d)}
                      aria-label={`Remove ${d.label}`}
                    >
                      <Trash2 size={14} />
                    </button>
                  </div>
                </div>
              </motion.div>
            );
          })}
        </div>
      )}

      <AddDeviceModal
        open={adding}
        nextNo={devices.length + 1}
        onClose={() => {
          setAdding(false);
          if (params.has('add')) setParams({}, { replace: true });
        }}
      />
      <LoginQrModal device={qrFor} onClose={() => setQrFor(null)} />
      <EditDevice device={edit} onClose={() => setEdit(null)} />
      <AddPinModal device={addPinFor} onClose={() => setAddPinFor(null)} />
      <ConfirmModal
        open={!!del}
        danger
        title="Remove this phone?"
        body={
          <>
            <b>{del?.label}</b> is removed from LOYXKY and loses access right away. Also delete its account ({del?.email}) in
            Firebase Console → Authentication if you won't reuse it.
          </>
        }
        confirmLabel="Remove"
        onConfirm={() => del && run(`Removed ${del.label}`, () => deleteDevice(del.id))}
        onClose={() => setDel(null)}
      />
    </div>
  );
}

// ---------------------------------------------------------------- add phone → QR

type Created = DeviceLogin & { label: string };

function AddDeviceModal({ open, nextNo, onClose }: { open: boolean; nextNo: number; onClose: () => void }) {
  const { push } = useToast();
  const no = String(nextNo).padStart(2, '0');
  const [form, setForm] = useState({ model: '', label: '', email: '', password: genPassword() });
  const [busy, setBusy] = useState(false);
  const [created, setCreated] = useState<Created | null>(null);

  useEffect(() => {
    if (open) {
      setForm({ model: '', label: '', email: '', password: genPassword() });
      setCreated(null);
    }
  }, [open]);

  const label = form.label.trim() || `Unit ${no}`;
  const email = (form.email.trim() || `unit${no}@loyxky.app`).toLowerCase();

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    setBusy(true);
    try {
      await provisionDevice({ label, email, password: form.password, model: form.model });
      setCreated({ label, email, password: form.password });
    } catch (err) {
      const code = (err as { code?: string }).code ?? '';
      push('error', code.includes('email-already-in-use') ? 'That email is already used by another phone.' : (err as Error).message);
    } finally {
      setBusy(false);
    }
  };

  if (created) {
    return (
      <Modal
        open={open}
        onClose={onClose}
        title={`${created.label} is ready`}
        description="Open LOYXKY on the phone, tap “Scan QR to sign in”, and point it at this code."
      >
        <QrPanel login={created} />
        <ModalActions>
          <button className="btn-primary" onClick={onClose}>
            Done
          </button>
        </ModalActions>
      </Modal>
    );
  }

  return (
    <Modal open={open} onClose={onClose} title="Add phone">
      <form onSubmit={submit} className="space-y-4">
        <div className="grid gap-4 sm:grid-cols-2">
          <label>
            <span className="label">Name</span>
            <input className="input" name="label" value={form.label} onChange={(e) => setForm({ ...form, label: e.target.value })} placeholder={label} />
          </label>
          <label>
            <span className="label">Model (optional)</span>
            <input className="input" name="model" value={form.model} onChange={(e) => setForm({ ...form, model: e.target.value })} placeholder="Redmi Note 13" />
          </label>
        </div>
        <details className="rounded-md border border-white/[0.08] px-3 py-2">
          <summary className="cursor-pointer select-none text-[13px] text-zinc-400 hover:text-zinc-200">Account details</summary>
          <div className="mt-3 space-y-3 pb-1">
            <label className="block">
              <span className="label">Email</span>
              <input className="input" name="deviceEmail" type="email" autoComplete="off" value={form.email} onChange={(e) => setForm({ ...form, email: e.target.value })} placeholder={email} />
            </label>
            <label className="block">
              <span className="label">Password</span>
              <div className="flex gap-2">
                <PasswordInput
                  wrapperClassName="relative min-w-0 flex-1"
                  className="input font-mono"
                  name="devicePassword"
                  autoComplete="new-password"
                  defaultVisible
                  value={form.password}
                  minLength={6}
                  required
                  onChange={(e) => setForm({ ...form, password: e.target.value })}
                />
                <button type="button" className="btn-icon shrink-0" onClick={() => setForm({ ...form, password: genPassword() })} aria-label="New password">
                  <RefreshCw size={14} />
                </button>
              </div>
            </label>
          </div>
        </details>
        <ModalActions>
          <button type="button" className="btn-ghost" onClick={onClose}>
            Cancel
          </button>
          <button className="btn-primary" disabled={busy}>
            {busy ? 'Creating…' : 'Create and show QR'}
          </button>
        </ModalActions>
      </form>
    </Modal>
  );
}

/** The sign-in QR code, plus the same details as text in case the camera can't be used. */
function QrPanel({ login }: { login: DeviceLogin }) {
  const [show, setShow] = useState(false);
  const [copied, setCopied] = useState(false);
  const copy = async () => {
    await navigator.clipboard.writeText(`Email: ${login.email}\nPassword: ${login.password}`);
    setCopied(true);
    window.setTimeout(() => setCopied(false), 1500);
  };
  return (
    <div>
      <div className="mx-auto w-fit rounded-lg bg-white p-4">
        <QRCodeSVG value={loginQrPayload(login)} size={220} level="M" />
      </div>
      <div className="mt-4 rounded-md border border-white/[0.08] bg-ink-900 text-sm">
        <div className="flex items-center justify-between gap-3 border-b border-white/[0.06] px-3 py-2">
          <span className="text-zinc-500">Email</span>
          <span className="truncate font-mono text-[13px]">{login.email}</span>
        </div>
        <div className="flex items-center justify-between gap-3 px-3 py-2">
          <span className="text-zinc-500">Password</span>
          <span className="flex items-center gap-2">
            <span className="font-mono text-[13px]">{show ? login.password : '••••••••••••'}</span>
            <button
              className="text-zinc-500 hover:text-zinc-200"
              onClick={() => setShow((s) => !s)}
              aria-label={show ? 'Hide password' : 'Show password'}
            >
              {show ? <EyeOff size={14} /> : <Eye size={14} />}
            </button>
          </span>
        </div>
      </div>
      <button className="btn-quiet btn-sm -ml-2.5 mt-2" onClick={copy}>
        {copied ? <Check size={14} /> : <Copy size={14} />} {copied ? 'Copied' : 'Copy email and password'}
      </button>
    </div>
  );
}

function LoginQrModal({ device, onClose }: { device: Device | null; onClose: () => void }) {
  const [login, setLogin] = useState<DeviceLogin | null>(null);
  const [state, setState] = useState<'loading' | 'ready' | 'missing' | 'error'>('loading');
  const [password, setPassword] = useState('');
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const deviceId = device?.id;

  useEffect(() => {
    if (!deviceId) return;
    let live = true;
    setLogin(null);
    setPassword('');
    setError('');
    setState('loading');
    fetchDeviceLogin(deviceId)
      .then((l) => {
        if (!live) return;
        setLogin(l);
        setState(l ? 'ready' : 'missing');
      })
      .catch((e) => {
        if (!live) return;
        setError((e as Error).message);
        setState('error');
      });
    return () => {
      live = false;
    };
  }, [deviceId]);

  const save = async (e: FormEvent) => {
    e.preventDefault();
    if (!device) return;
    setBusy(true);
    setError('');
    try {
      setLogin(await saveDeviceLogin(device, password));
      setState('ready');
    } catch (err) {
      setError((err as Error).message);
    } finally {
      setBusy(false);
    }
  };

  return (
    <Modal
      open={!!device}
      onClose={onClose}
      title={`Sign-in QR · ${device?.label ?? ''}`}
      description={state === 'ready' ? 'Open LOYXKY on the phone, tap “Scan QR to sign in”, and point it at this code.' : undefined}
    >
      {state === 'loading' && <p className="py-10 text-center text-sm text-zinc-500">Loading…</p>}
      {state === 'error' && <p className="text-sm text-red-400">{error}</p>}
      {state === 'ready' && login && (
        <>
          <QrPanel login={login} />
          <ModalActions>
            <button
              className="btn-quiet mr-auto"
              onClick={() => {
                setPassword('');
                setError('');
                setState('missing');
              }}
            >
              Password changed?
            </button>
            <button className="btn-primary" onClick={onClose}>
              Done
            </button>
          </ModalActions>
        </>
      )}
      {state === 'missing' && (
        <form onSubmit={save}>
          <p className="text-sm text-zinc-400">
            {login
              ? "If this phone's password was reset, enter the new one to make a fresh QR code."
              : 'This phone was added before QR sign-in. Enter its password once to make its QR code.'}
          </p>
          <label className="mt-4 block">
            <span className="label">Password for {device?.email}</span>
            <PasswordInput className="input font-mono" name="devicePassword" autoComplete="new-password" value={password} onChange={(e) => setPassword(e.target.value)} minLength={6} required autoFocus />
          </label>
          {error && <p className="mt-2 text-sm text-red-400">{error}</p>}
          <ModalActions>
            <button type="button" className="btn-ghost" onClick={onClose}>
              Cancel
            </button>
            <button className="btn-primary" disabled={busy || password.length < 6}>
              {busy ? 'Checking…' : 'Make QR code'}
            </button>
          </ModalActions>
        </form>
      )}
    </Modal>
  );
}

// ---------------------------------------------------------------- edit

function EditDevice({ device, onClose }: { device: Device | null; onClose: () => void }) {
  const { run } = useToast();
  const [form, setForm] = useState({ label: '', model: '', notes: '' });
  const [id, setId] = useState<string | null>(null);
  if ((device?.id ?? null) !== id) {
    setId(device?.id ?? null);
    setForm({ label: device?.label ?? '', model: device?.model ?? '', notes: device?.notes ?? '' });
  }
  return (
    <Modal open={!!device} onClose={onClose} title="Edit phone">
      <div className="space-y-4">
        <label className="block">
          <span className="label">Name</span>
          <input className="input" name="label" value={form.label} onChange={(e) => setForm({ ...form, label: e.target.value })} />
        </label>
        <label className="block">
          <span className="label">Model</span>
          <input className="input" name="model" value={form.model} onChange={(e) => setForm({ ...form, model: e.target.value })} />
        </label>
        <label className="block">
          <span className="label">Notes</span>
          <textarea className="input min-h-20" name="notes" value={form.notes} onChange={(e) => setForm({ ...form, notes: e.target.value })} />
        </label>
      </div>
      <ModalActions>
        <button className="btn-ghost" onClick={onClose}>
          Cancel
        </button>
        <button
          className="btn-primary"
          disabled={!form.label.trim()}
          onClick={async () => {
            if (device && (await run('Saved', () => updateDeviceMeta(device.id, form)))) onClose();
          }}
        >
          Save
        </button>
      </ModalActions>
    </Modal>
  );
}

// ---------------------------------------------------------------- owner PINs (per phone)

/** The owner PINs of one rental phone: any of them unlocks it and signs it out. */
function OwnerPins({ device: d, onAdd }: { device: Device; onAdd: () => void }) {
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
    <div className="border-t border-white/[0.06] px-4 py-3">
      <div className="flex items-center justify-between gap-2">
        <span className="text-xs text-zinc-500">
          Owner PINs <span className="tabular">{pins.length}/{MAX_UNLOCK_PINS}</span>
        </span>
        <div className="flex items-center gap-1">
          {pins.length > 0 && (
            <button className="btn-quiet btn-sm h-7 px-2 text-xs" onClick={toggleReveal} disabled={loading}>
              {plain ? <EyeOff size={13} /> : <Eye size={13} />} {plain ? 'Hide' : 'Show'}
            </button>
          )}
          <button
            className="btn-quiet btn-sm h-7 px-2 text-xs"
            disabled={d.status !== 'AVAILABLE' || requested || full}
            title={d.status !== 'AVAILABLE' ? 'Only while the phone is not rented' : full ? `At most ${MAX_UNLOCK_PINS} PINs` : undefined}
            onClick={onAdd}
          >
            <Plus size={13} /> Add
          </button>
        </div>
      </div>

      {pins.length === 0 && !requested && <p className="mt-1 text-xs text-amber-300/90">None yet. Only the master PIN can unlock this phone.</p>}
      {pins.length > 0 && (
        <ul className="mt-1.5 space-y-1">
          {pins.map(([id, p]) => (
            <li key={id} className="flex items-center gap-2 text-sm">
              <KeyRound size={13} className="shrink-0 text-zinc-600" />
              <span className="min-w-0 flex-1 truncate text-zinc-300">{p.label || 'PIN'}</span>
              <span className="tabular font-mono text-[13px] tracking-[0.2em] text-zinc-400">{plain ? plain[id] || '—' : '••••'}</span>
              <button
                className="rounded p-1 text-zinc-600 hover:bg-white/[0.06] hover:text-red-400"
                onClick={() => setRemoving({ id, label: p.label || 'PIN' })}
                aria-label={`Remove ${p.label || 'PIN'}`}
              >
                <Trash2 size={13} />
              </button>
            </li>
          ))}
        </ul>
      )}
      {requested && (
        <div className="mt-2 flex items-center justify-between gap-2 rounded-md border border-sky-400/20 bg-sky-400/[0.05] px-2.5 py-2 text-xs text-sky-200">
          <span>Adding “{d.unlockSetup?.label || 'Owner'}”: type the PIN on the phone.</span>
          <button className="text-sky-300/80 hover:text-sky-100" onClick={() => run('Request cancelled', () => cancelUnlockSetupRequest(d))}>
            Cancel
          </button>
        </div>
      )}

      <ConfirmModal
        open={!!removing}
        danger
        title="Remove this PIN?"
        body={
          <>
            <b>{removing?.label}</b> will no longer unlock <b>{d.label}</b>. The phone forgets it the next time it is online.
            {pins.length === 1 && ' This is the last PIN, so only the master PIN will unlock this phone.'}
          </>
        }
        confirmLabel="Remove PIN"
        onConfirm={() => removing && run(`Removed PIN “${removing.label}”`, () => removeUnlockPin(d, removing.id))}
        onClose={() => setRemoving(null)}
      />
    </div>
  );
}

/** Name the new PIN, then send the request to that phone (PIN only; fingerprint shown with the reason). */
function AddPinModal({ device, onClose }: { device: Device | null; onClose: () => void }) {
  const { run } = useToast();
  const count = device ? Object.keys(device.unlockPins ?? {}).length : 0;
  const [label, setLabel] = useState('');
  const [forId, setForId] = useState<string | null>(null);
  if ((device?.id ?? null) !== forId) {
    setForId(device?.id ?? null);
    setLabel(count === 0 ? 'Owner' : `Staff ${count}`);
  }
  const send = async () => {
    if (device && (await run(`Sent to ${device.label}. Type the PIN on the phone.`, () => requestUnlockSetup(device, label)))) onClose();
  };
  return (
    <Modal
      open={!!device}
      onClose={onClose}
      title={`Add owner PIN · ${device?.label ?? ''}`}
      description="Any of a phone's PINs unlocks it when it's locked and is needed to sign it out. You type the PIN on the phone itself."
    >
      <label className="block">
        <span className="label">Whose PIN is this?</span>
        <input className="input" name="pinName" value={label} maxLength={24} onChange={(e) => setLabel(e.target.value)} placeholder="Staff - Ana" />
      </label>
      <div className="mt-4 space-y-2">
        <div className="flex items-center gap-3 rounded-md border border-white/15 px-3 py-2.5">
          <KeyRound size={16} className="text-zinc-300" />
          <div className="flex-1">
            <div className="text-sm font-medium">PIN</div>
            <div className="text-xs text-zinc-500">4–8 digits. Works offline.</div>
          </div>
          <Check size={15} className="text-zinc-300" />
        </div>
        <div className="flex items-center gap-3 rounded-md border border-white/[0.06] px-3 py-2.5 opacity-50" aria-disabled="true">
          <Fingerprint size={16} className="text-zinc-500" />
          <div className="flex-1">
            <div className="text-sm font-medium">Fingerprint</div>
            <div className="text-xs text-zinc-500">
              Not possible on rental phones: Android only keeps fingerprints while a screen lock is set, which would lock the renter out.
            </div>
          </div>
        </div>
      </div>
      <ModalActions>
        <button className="btn-ghost" onClick={onClose}>
          Cancel
        </button>
        <button className="btn-primary" disabled={!label.trim()} onClick={send}>
          Send to phone
        </button>
      </ModalActions>
    </Modal>
  );
}
