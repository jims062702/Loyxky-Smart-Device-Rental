import { createContext, useContext, useMemo, useState, type ReactNode } from 'react';
import { Link } from 'react-router-dom';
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
import { ConfirmModal, DurationPicker, Modal, ModalActions, PaidToggle, useToast } from './ui';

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
        title="End the session?"
        body={
          <>
            <b>{confirm?.device.label}</b> gets no extra time. The session ends and the phone locks until the next
            rental.
          </>
        }
        confirmLabel="End session"
        onConfirm={() => confirm && run(`${confirm.device.label} unlocked — session ended`, () => unlockOnly(confirm.device))}
        onClose={() => setConfirm(null)}
      />
      <ConfirmModal
        open={confirm?.kind === 'lock'}
        danger
        title="Lock this phone now?"
        body={
          <>
            <b>{confirm?.device.label}</b> locks right away and plays the "Bayad, bayad!" alarm at full volume until you
            silence or unlock it.
          </>
        }
        confirmLabel="Lock now"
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
  // Walk-ins have no renter record to charge, so they always pay upfront.
  const isPaid = renter ? paid : true;

  const submit = async () => {
    if (!device || seconds < 60) return;
    setBusy(true);
    const who = renter ? renter.name : 'a walk-in';
    const ok = await run(`Session started on ${device.label} for ${who}`, () =>
      startSession(device, renter, seconds, isPaid),
    );
    setBusy(false);
    if (ok) onClose();
  };

  return (
    <Modal open={open} onClose={onClose} title="Start session" wide>
      <div className="grid gap-4 sm:grid-cols-2">
        <label>
          <span className="label">Phone</span>
          <select className="input" name="device" value={deviceId} onChange={(e) => setDeviceId(e.target.value)}>
            <option value="">Choose a phone</option>
            {available.map((d) => (
              <option key={d.id} value={d.id}>{d.label}</option>
            ))}
          </select>
          {available.length === 0 && <p className="mt-1.5 text-xs text-amber-300">No phone is available right now.</p>}
        </label>
        <label>
          <span className="label">Renter</span>
          <select className="input" name="renter" value={renterId} onChange={(e) => setRenterId(e.target.value)}>
            <option value="">Walk-in (no renter)</option>
            {renters.map((r) => (
              <option key={r.id} value={r.id}>
                {r.name}{r.total_utang > 0 ? ` — utang ${formatPeso(r.total_utang)}` : ''}
              </option>
            ))}
          </select>
          <Link to="/renters" onClick={onClose} className="mt-1.5 inline-block text-xs text-zinc-400 hover:text-zinc-100">
            Add a new renter
          </Link>
          <span className="mt-1.5 block text-xs text-zinc-500">Optional. Pick a renter only to track utang.</span>
        </label>
      </div>

      {renter && (
        <div className="mt-4 flex items-center justify-between rounded-md border border-white/[0.08] bg-ink-900 px-3 py-2.5 text-sm">
          <span className="text-zinc-400">Previous balance</span>
          <span className={`tabular font-medium ${renter.total_utang > 0 ? 'text-amber-300' : 'text-zinc-100'}`}>
            {formatPeso(renter.total_utang)}
          </span>
        </div>
      )}

      <div className="mt-5">
        <span className="label">Duration</span>
        <DurationPicker seconds={seconds} onChange={setSeconds} />
      </div>

      <div className="mt-5">
        <span className="label">Payment</span>
        {renter ? (
          <PaidToggle paid={paid} onChange={setPaid} />
        ) : (
          <p className="well px-3 py-2.5 text-sm text-zinc-400">
            Walk-in: paid upfront. To add to utang, pick a renter.
          </p>
        )}
      </div>

      <div className="mt-5 rounded-md border border-white/[0.08] bg-ink-900 px-3 py-2.5 text-sm">
        <Row k="Charge" v={formatPeso(amount)} />
        {renter && !isPaid && <Row k="New utang balance" v={formatPeso(renter.total_utang + amount)} warn />}
        {renter && isPaid && renter.total_utang > 0 && <Row k="Outstanding utang (unchanged)" v={formatPeso(renter.total_utang)} />}
      </div>

      <ModalActions>
        <button className="btn-ghost" onClick={onClose}>Cancel</button>
        <button className="btn-primary" disabled={!device || seconds < 60 || busy} onClick={submit}>
          Start {formatDuration(seconds)} · {formatPeso(amount)}
        </button>
      </ModalActions>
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
  const walkIn = !device.renterId;
  const isPaid = walkIn ? true : paid;

  const submit = async () => {
    setBusy(true);
    const ok = await run(
      `${wasLocked ? 'Extend & Continue' : 'Extended'} ${device.label} +${formatDuration(seconds)}`,
      () => extendSession(device, seconds, isPaid, wasLocked),
    );
    setBusy(false);
    if (ok) onClose();
  };

  return (
    <Modal
      open
      onClose={onClose}
      title={`${wasLocked ? 'Extend & continue' : 'Extend time'} · ${device.label}`}
      description={wasLocked ? 'The phone unlocks and the same session continues with the new time.' : undefined}
    >
      <dl className="mb-5 grid grid-cols-3 divide-x divide-white/[0.08] rounded-md border border-white/[0.08] bg-ink-900 text-sm">
        <div className="px-3 py-2">
          <dt className="text-xs text-zinc-500">Renter</dt>
          <dd className="truncate font-medium">{device.renterName ?? '—'}</dd>
        </div>
        <div className="px-3 py-2">
          <dt className="text-xs text-zinc-500">Time left</dt>
          <dd className="tabular font-medium">{formatClock(remaining)}</dd>
        </div>
        <div className="px-3 py-2">
          <dt className="text-xs text-zinc-500">Utang</dt>
          <dd className={`tabular font-medium ${renter && renter.total_utang > 0 ? 'text-amber-300' : ''}`}>
            {renter ? formatPeso(renter.total_utang) : '—'}
          </dd>
        </div>
      </dl>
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
          {walkIn ? (
            <p className="well px-3 py-2.5 text-sm text-zinc-400">Walk-in: paid upfront.</p>
          ) : (
            <PaidToggle paid={paid} onChange={setPaid} />
          )}
        </div>
      )}
      <ModalActions>
        <button className="btn-ghost" onClick={onClose}>Cancel</button>
        <button className="btn-primary" disabled={seconds < 60 || busy} onClick={submit}>
          {wasLocked ? 'Extend & continue' : 'Extend'} · {formatPeso(amount)}
        </button>
      </ModalActions>
    </Modal>
  );
}

function Row({ k, v, warn }: { k: string; v: string; warn?: boolean }) {
  return (
    <div className="flex items-center justify-between py-0.5">
      <span className="text-zinc-500">{k}</span>
      <span className={`tabular font-medium ${warn ? 'text-amber-300' : 'text-zinc-100'}`}>{v}</span>
    </div>
  );
}
