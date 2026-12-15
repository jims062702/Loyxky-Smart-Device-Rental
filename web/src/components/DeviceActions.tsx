import { createContext, useContext, useMemo, useState, type ReactNode } from 'react';
import { Link } from 'react-router-dom';
import { Smartphone, UserRound, Wallet } from 'lucide-react';
import {
  extendSession,
  pauseSession,
  remoteLock,
  resumeSession,
  silenceAlarm,
  startSession,
  startTestSession,
  testAlarmOnDevice,
  unlockOnly,
} from '../lib/actions';
import { liveRemaining, needsAttention } from '../lib/live';
import { EXTEND_PRESETS, formatClock, formatDuration, formatPeso, priceFor } from '../lib/pricing';
import type { Device } from '../lib/types';
import { useAdminData } from '../hooks/useAdminData';
import { ConfirmModal, DurationPicker, Modal, PaidToggle, useToast } from './ui';

interface Api {
  openStart: (device?: Device) => void;
  openExtend: (device: Device) => void;
  confirmUnlockOnly: (device: Device) => void;
  confirmLock: (device: Device) => void;
  startTest: (device: Device) => void;
  pause: (device: Device) => void;
  resume: (device: Device) => void;
  silence: (device: Device) => void;
  testAlarm: (device: Device) => void;
}

const Ctx = createContext<Api | null>(null);
export const useDeviceActions = () => {
  const v = useContext(Ctx);
  if (!v) throw new Error('useDeviceActions outside provider');
  return v;
};

type Confirm = { kind: 'unlock' | 'lock'; device: Device } | null;

export function DeviceActionsProvider({ children }: { children: ReactNode }) {
  const { run } = useToast();
  const [startFor, setStartFor] = useState<Device | null | undefined>(undefined); // undefined = closed
  const [extendFor, setExtendFor] = useState<Device | null>(null);
  const [confirm, setConfirm] = useState<Confirm>(null);

  const api = useMemo<Api>(
    () => ({
      openStart: (d) => setStartFor(d ?? null),
      openExtend: (d) => setExtendFor(d),
      confirmUnlockOnly: (d) => setConfirm({ kind: 'unlock', device: d }),
      confirmLock: (d) => setConfirm({ kind: 'lock', device: d }),
      startTest: (d) => run(`Test Unit - 1 Min started on ${d.label}`, () => startTestSession(d)),
      pause: (d) => run(`${d.label} paused`, () => pauseSession(d)),
      resume: (d) => run(`${d.label} resumed`, () => resumeSession(d)),
      silence: (d) => run(`Alarm silenced on ${d.label}`, () => silenceAlarm(d)),
      testAlarm: (d) => run(`Test alarm sent to ${d.label}`, () => testAlarmOnDevice(d)),
    }),
    [run],
  );

  return (
    <Ctx.Provider value={api}>
      {children}
      <StartSessionModal
        open={startFor !== undefined}
        initialDevice={startFor ?? null}
        onClose={() => setStartFor(undefined)}
      />
      <ExtendModal device={extendFor} onClose={() => setExtendFor(null)} />
      <ConfirmModal
        open={confirm?.kind === 'unlock'}
        danger
        title="Unlock Only (End Session)?"
        body={
          <>
            <b>{confirm?.device.label}</b> will unlock with <b>no additional time</b>. The renter's
            session ends and the phone goes back to <b>Available</b>.
          </>
        }
        confirmLabel="Unlock & End Session"
        onConfirm={() => confirm && run(`${confirm.device.label} unlocked — session ended`, () => unlockOnly(confirm.device))}
        onClose={() => setConfirm(null)}
      />
      <ConfirmModal
        open={confirm?.kind === 'lock'}
        danger
        title="Remote lock this phone?"
        body={
          <>
            <b>{confirm?.device.label}</b> locks immediately and plays the max-volume
            <i> "Bayad, bayad, bayad, bayad!"</i> alarm until silenced or unlocked.
          </>
        }
        confirmLabel="Lock Now"
        onConfirm={() => confirm && run(`Lock sent to ${confirm.device.label}`, () => remoteLock(confirm.device))}
        onClose={() => setConfirm(null)}
      />
    </Ctx.Provider>
  );
}

// ---------------------------------------------------------------- Start Session

function StartSessionModal({
  open,
  initialDevice,
  onClose,
}: {
  open: boolean;
  initialDevice: Device | null;
  onClose: () => void;
}) {
  const { devices, renters, renterById } = useAdminData();
  const { run } = useToast();
  const available = devices.filter((d) => d.status === 'AVAILABLE');
  const [deviceId, setDeviceId] = useState('');
  const [renterId, setRenterId] = useState('');
  const [seconds, setSeconds] = useState(3600);
  const [paid, setPaid] = useState(true);
  const [busy, setBusy] = useState(false);

  // Reset when (re)opened.
  const [openedFor, setOpenedFor] = useState<string | null>(null);
  const key = open ? `open:${initialDevice?.id ?? ''}` : null;
  if (key !== openedFor) {
    setOpenedFor(key);
    if (open) {
      setDeviceId(initialDevice?.id ?? available[0]?.id ?? '');
      setRenterId('');
      setSeconds(3600);
      setPaid(true);
    }
  }

  const device = devices.find((d) => d.id === deviceId) ?? null;
  const renter = renterById.get(renterId) ?? null;
  const amount = priceFor(seconds);

  const submit = async () => {
    if (!device || !renter || seconds < 60) return;
    setBusy(true);
    const ok = await run(`Session started on ${device.label} for ${renter.name}`, () =>
      startSession(device, renter, seconds, paid),
    );
    setBusy(false);
    if (ok) onClose();
  };

  return (
    <Modal open={open} onClose={onClose} title="Start Session" wide>
      <div className="grid gap-4 sm:grid-cols-2">
        <label>
          <span className="label flex items-center gap-1"><Smartphone size={13} /> Device</span>
          <select className="input" value={deviceId} onChange={(e) => setDeviceId(e.target.value)}>
            <option value="">Select an available unit…</option>
            {available.map((d) => (
              <option key={d.id} value={d.id}>{d.label}</option>
            ))}
          </select>
          {available.length === 0 && <p className="mt-1 text-xs text-amber-300">No units are Available right now.</p>}
        </label>
        <label>
          <span className="label flex items-center gap-1"><UserRound size={13} /> Renter</span>
          <select className="input" value={renterId} onChange={(e) => setRenterId(e.target.value)}>
            <option value="">Select renter…</option>
            {renters.map((r) => (
              <option key={r.id} value={r.id}>
                {r.name}{r.total_utang > 0 ? ` — utang ${formatPeso(r.total_utang)}` : ''}
              </option>
            ))}
          </select>
          <Link to="/renters" onClick={onClose} className="mt-1 inline-block text-xs text-brand-300 hover:underline">
            + Add a new renter
          </Link>
        </label>
      </div>

      {renter && (
        <div
          className={`mt-4 flex items-center justify-between rounded-xl border px-4 py-3 ${
            renter.total_utang > 0 ? 'border-amber-400/40 bg-amber-400/10' : 'border-emerald-400/30 bg-emerald-400/10'
          }`}
        >
          <span className="flex items-center gap-2 text-sm"><Wallet size={16} /> Previous Balance (total_utang)</span>
          <span className="tabular text-lg font-bold">{formatPeso(renter.total_utang)}</span>
        </div>
      )}

      <div className="mt-5">
        <span className="label">Duration</span>
        <DurationPicker seconds={seconds} onChange={setSeconds} />
      </div>

      <div className="mt-5">
        <span className="label">Payment</span>
        <PaidToggle paid={paid} onChange={setPaid} />
      </div>

      <div className="mt-5 rounded-xl bg-ink-900 p-4 text-sm">
        <Row k="Charge" v={formatPeso(amount)} />
        {renter && !paid && <Row k="New utang balance" v={formatPeso(renter.total_utang + amount)} warn />}
        {renter && paid && renter.total_utang > 0 && <Row k="Outstanding utang (unchanged)" v={formatPeso(renter.total_utang)} />}
      </div>

      <div className="mt-6 flex justify-end gap-2">
        <button className="btn-ghost" onClick={onClose}>Cancel</button>
        <button className="btn-primary" disabled={!device || !renter || seconds < 60 || busy} onClick={submit}>
          Start {formatDuration(seconds)} · {formatPeso(amount)}
        </button>
      </div>
    </Modal>
  );
}

// ---------------------------------------------------------------- Extend

function ExtendModal({ device, onClose }: { device: Device | null; onClose: () => void }) {
  const { renterById } = useAdminData();
  const { run } = useToast();
  const [seconds, setSeconds] = useState(3600);
  const [paid, setPaid] = useState(true);
  const [busy, setBusy] = useState(false);
  const [lastId, setLastId] = useState<string | null>(null);
  if ((device?.id ?? null) !== lastId) {
    setLastId(device?.id ?? null);
    setSeconds(device?.isTestSession ? 60 : 3600);
    setPaid(true);
  }
  if (!device) return <Modal open={false} onClose={onClose} title="">{null}</Modal>;

  const now = Date.now();
  const wasLocked = needsAttention(device, now);
  const renter = device.renterId ? renterById.get(device.renterId) : undefined;
  const amount = device.isTestSession ? 0 : priceFor(seconds);
  const remaining = wasLocked ? 0 : liveRemaining(device, now);

  const submit = async () => {
    setBusy(true);
    const ok = await run(
      `${wasLocked ? 'Extend & Continue' : 'Extended'} ${device.label} +${formatDuration(seconds)}`,
      () => extendSession(device, seconds, paid, wasLocked),
    );
    setBusy(false);
    if (ok) onClose();
  };

  return (
    <Modal open onClose={onClose} title={wasLocked ? `Extend & Continue — ${device.label}` : `Extend Time — ${device.label}`}>
      <div className="mb-4 grid grid-cols-2 gap-3 text-sm">
        <div className="rounded-xl bg-ink-900 p-3">
          <div className="text-xs text-slate-400">Renter</div>
          <div className="font-semibold">{device.renterName ?? '—'}</div>
        </div>
        <div className="rounded-xl bg-ink-900 p-3">
          <div className="text-xs text-slate-400">Time left now</div>
          <div className="tabular font-semibold">{formatClock(remaining)}</div>
        </div>
      </div>
      {renter && (
        <p className="mb-4 text-sm text-slate-400">
          Current utang: <b className="text-amber-300">{formatPeso(renter.total_utang)}</b>
        </p>
      )}
      <span className="label">Add time</span>
      <DurationPicker
        seconds={seconds}
        onChange={setSeconds}
        presets={device.isTestSession ? [{ label: '+1m', seconds: 60 }, ...EXTEND_PRESETS] : EXTEND_PRESETS}
        free={device.isTestSession}
      />
      {!device.isTestSession && (
        <div className="mt-4">
          <span className="label">Payment</span>
          <PaidToggle paid={paid} onChange={setPaid} />
        </div>
      )}
      {wasLocked && (
        <p className="mt-4 rounded-xl border border-sky-400/30 bg-sky-400/10 p-3 text-sm text-sky-100">
          The phone unlocks and the same renter session continues with the new time.
        </p>
      )}
      <div className="mt-6 flex justify-end gap-2">
        <button className="btn-ghost" onClick={onClose}>Cancel</button>
        <button className="btn-primary" disabled={seconds < 60 || busy} onClick={submit}>
          {wasLocked ? 'Extend & Continue' : 'Extend'} · {formatPeso(amount)}
        </button>
      </div>
    </Modal>
  );
}

function Row({ k, v, warn }: { k: string; v: string; warn?: boolean }) {
  return (
    <div className="flex items-center justify-between py-0.5">
      <span className="text-slate-400">{k}</span>
      <span className={`tabular font-semibold ${warn ? 'text-amber-300' : ''}`}>{v}</span>
    </div>
  );
}
