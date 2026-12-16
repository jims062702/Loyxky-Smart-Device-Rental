import { createContext, useContext, useMemo, useState, type ReactNode } from 'react';
import { Link } from 'react-router-dom';
import { Hourglass, Info } from 'lucide-react';
import {
  extendSession,
  pauseSession,
  phoneOfRenter,
  remoteLock,
  resumeSession,
  savedSecondsOf,
  silenceAlarm,
  startSession,
  startTestSession,
  testAlarmOnDevice,
  unlockOnly,
} from '../lib/actions';
import { liveRemaining, needsAttention } from '../lib/live';
import { DURATION_PRESETS, EXTEND_PRESETS, formatClock, formatDuration, formatPeso, priceFor } from '../lib/pricing';
import type { Device, Renter } from '../lib/types';
import { useAdminData } from '../hooks/useAdminData';
import { useNow } from '../hooks/useNow';
import { ConfirmModal, DurationPicker, Modal, ModalActions, PaidToggle, useToast } from './ui';

interface Api {
  /** Optional: preselect the phone and/or the renter. */
  openStart: (device?: Device, renter?: Renter) => void;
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
type StartFor = { device: Device | null; renterId: string | null } | undefined; // undefined = closed

export function DeviceActionsProvider({ children }: { children: ReactNode }) {
  const { run } = useToast();
  const [startFor, setStartFor] = useState<StartFor>(undefined);
  const [extendFor, setExtendFor] = useState<Device | null>(null);
  const [confirm, setConfirm] = useState<Confirm>(null);

  const api = useMemo<Api>(
    () => ({
      openStart: (d, r) => setStartFor({ device: d ?? null, renterId: r?.id ?? null }),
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
        initialDevice={startFor?.device ?? null}
        initialRenterId={startFor?.renterId ?? null}
        onClose={() => setStartFor(undefined)}
      />
      <ExtendModal device={extendFor} onClose={() => setExtendFor(null)} />
      <EndSessionModal device={confirm?.kind === 'unlock' ? confirm.device : null} onClose={() => setConfirm(null)} />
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
  initialRenterId,
  onClose,
}: {
  open: boolean;
  initialDevice: Device | null;
  initialRenterId: string | null;
  onClose: () => void;
}) {
  const { devices, renters, renterById } = useAdminData();
  const { run } = useToast();
  const available = devices.filter((d) => d.status === 'AVAILABLE');
  const [deviceId, setDeviceId] = useState('');
  const [renterId, setRenterId] = useState('');
  /** Time bought now, on top of the renter's saved time. */
  const [seconds, setSeconds] = useState(3600);
  const [paid, setPaid] = useState(true);
  const [busy, setBusy] = useState(false);

  // A renter coming back with saved time can start on it alone; everyone else buys time.
  const defaultAdd = (r: Renter | null | undefined) => (savedSecondsOf(r) > 0 ? 0 : 3600);
  const pickRenter = (id: string) => {
    setRenterId(id);
    setSeconds(defaultAdd(renterById.get(id)));
  };

  // Reset when (re)opened.
  const [openedFor, setOpenedFor] = useState<string | null>(null);
  const key = open ? `open:${initialDevice?.id ?? ''}:${initialRenterId ?? ''}` : null;
  if (key !== openedFor) {
    setOpenedFor(key);
    if (open) {
      const r = initialRenterId ? renterById.get(initialRenterId) : undefined;
      setDeviceId(initialDevice?.id ?? available[0]?.id ?? '');
      setRenterId(r?.id ?? '');
      setSeconds(defaultAdd(r));
      setPaid(true);
    }
  }

  const device = devices.find((d) => d.id === deviceId) ?? null;
  const renter = renterById.get(renterId) ?? null;
  const saved = savedSecondsOf(renter);
  const total = saved + seconds;
  const amount = priceFor(seconds);
  const buying = seconds > 0;
  // Walk-ins have no renter record to charge, so they always pay upfront.
  const isPaid = renter ? paid : true;
  const elsewhere = renter ? phoneOfRenter(devices, renter.id) : null;
  const canStart = !!device && total > 0 && (!buying || seconds >= 60) && !busy;

  const submit = async () => {
    if (!device || !canStart) return;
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
          <select className="input" name="renter" value={renterId} onChange={(e) => pickRenter(e.target.value)}>
            <option value="">Walk-in (no renter)</option>
            {renters.map((r) => {
              const extra = [
                savedSecondsOf(r) > 0 ? `${formatDuration(savedSecondsOf(r))} saved` : '',
                r.total_utang > 0 ? `utang ${formatPeso(r.total_utang)}` : '',
              ].filter(Boolean);
              return (
                <option key={r.id} value={r.id}>
                  {r.name}{extra.length ? ` — ${extra.join(' · ')}` : ''}
                </option>
              );
            })}
          </select>
          <Link to="/renters" onClick={onClose} className="mt-1.5 inline-block text-xs text-zinc-400 hover:text-zinc-100">
            Add a new renter
          </Link>
          <span className="mt-1.5 block text-xs text-zinc-500">Optional. A renter keeps unused time and can have utang.</span>
        </label>
      </div>

      {renter && (
        <dl className="mt-4 grid grid-cols-2 divide-x divide-white/[0.08] rounded-md border border-white/[0.08] bg-ink-900 text-sm">
          <div className="px-3 py-2.5">
            <dt className="flex items-center gap-1.5 text-xs text-zinc-500">
              <Hourglass size={12} /> Saved time
            </dt>
            <dd className={`tabular mt-0.5 text-base font-semibold ${saved > 0 ? 'text-sky-300' : 'text-zinc-500'}`}>
              {formatClock(saved)}
            </dd>
          </div>
          <div className="px-3 py-2.5">
            <dt className="text-xs text-zinc-500">Utang</dt>
            <dd className={`tabular mt-0.5 text-base font-semibold ${renter.total_utang > 0 ? 'text-amber-300' : 'text-zinc-100'}`}>
              {formatPeso(renter.total_utang)}
            </dd>
          </div>
        </dl>
      )}
      {elsewhere && (
        <p className="mt-2 flex items-start gap-1.5 text-xs text-amber-300">
          <Info size={13} className="mt-px shrink-0" />
          {renter?.name} is using {elsewhere.label} right now. Their time is on that phone until it ends.
        </p>
      )}

      <div className="mt-5">
        <span className="label">
          {renter && saved > 0 ? (
            <>
              Add more time <span className="font-normal text-zinc-500">(optional)</span>
            </>
          ) : (
            'Duration'
          )}
        </span>
        <DurationPicker
          seconds={seconds}
          onChange={setSeconds}
          presets={renter && saved > 0 ? [{ label: 'None', seconds: 0 }, ...DURATION_PRESETS] : DURATION_PRESETS}
        />
        {renter && saved === 0 && !buying && (
          <p className="mt-2 text-xs text-amber-300">
            {renter.name} has no saved time. Add time (paid or utang) to start.
          </p>
        )}
      </div>

      {buying && (
        <div className="mt-5">
          <span className="label">Payment</span>
          {renter ? (
            <PaidToggle paid={paid} onChange={setPaid} />
          ) : (
            <p className="well px-3 py-2.5 text-sm text-zinc-400">
              Walk-in: paid upfront. To add to utang or keep unused time, pick a renter.
            </p>
          )}
        </div>
      )}

      <div className="mt-5 rounded-md border border-white/[0.08] bg-ink-900 px-3 py-2.5 text-sm">
        {saved > 0 && <Row k="Saved time used" v={formatClock(saved)} />}
        {saved > 0 && buying && <Row k="Time bought now" v={formatDuration(seconds)} />}
        <Row k="Phone starts with" v={formatClock(total)} strong />
        <Row k="Charge" v={formatPeso(amount)} />
        {renter && buying && !isPaid && <Row k="New utang balance" v={formatPeso(renter.total_utang + amount)} warn />}
        {renter && (!buying || isPaid) && renter.total_utang > 0 && (
          <Row k="Outstanding utang (unchanged)" v={formatPeso(renter.total_utang)} />
        )}
      </div>

      <ModalActions>
        <button className="btn-ghost" onClick={onClose}>Cancel</button>
        <button className="btn-primary" disabled={!canStart} onClick={submit}>
          {total > 0 ? `Start ${formatDuration(total)} · ${formatPeso(amount)}` : 'Add time to start'}
        </button>
      </ModalActions>
    </Modal>
  );
}

// ---------------------------------------------------------------- End session

/**
 * "End session": the phone locks until the next rental. A renter's time left goes back to their saved time
 * (the phone counts it exactly when it gets the command). Walk-ins have no record to keep it on.
 */
function EndSessionModal({ device, onClose }: { device: Device | null; onClose: () => void }) {
  const { run } = useToast();
  const now = useNow(1000);
  const [save, setSave] = useState(true);
  const [lastId, setLastId] = useState<string | null>(null);
  if ((device?.id ?? null) !== lastId) {
    setLastId(device?.id ?? null);
    setSave(true);
  }
  const d = device;
  const left = d ? liveRemaining(d, now) : 0;
  const name = d?.renterName ?? 'The renter';
  const canSave = !!d && !d.isTestSession && !!d.renterId && left > 0;
  const walkInLoses = !!d && !d.isTestSession && !d.renterId && left > 0;

  const confirm = () => {
    if (!d) return;
    const keep = canSave && save;
    run(`${d.label}: session ended${keep ? ` · ${name}'s time saved` : ''}`, () => unlockOnly(d, keep));
    onClose();
  };

  return (
    <Modal open={!!d} onClose={onClose} title="End the session?">
      <div className="text-sm leading-relaxed text-zinc-400 [&_b]:font-medium [&_b]:text-zinc-100">
        <b>{d?.label}</b> gets no extra time and locks until the next rental.
      </div>
      {canSave && (
        <label className="mt-4 flex cursor-pointer items-start gap-3 rounded-md border border-white/[0.08] bg-ink-900 px-3 py-3">
          <input
            type="checkbox"
            name="saveTime"
            checked={save}
            onChange={(e) => setSave(e.target.checked)}
            className="mt-0.5 h-4 w-4 shrink-0 accent-sky-400"
          />
          <span className="text-sm">
            <span className="font-medium text-zinc-100">Save {name}'s time left</span>
            <span className="mt-0.5 block text-[13px] leading-5 text-zinc-400">
              About <span className="tabular text-sky-300">{formatClock(left)}</span> goes back to their saved time for the
              next rental. The phone counts the exact time when it gets this.
            </span>
          </span>
        </label>
      )}
      {walkInLoses && (
        <p className="well mt-4 px-3 py-2.5 text-[13px] leading-5 text-zinc-400">
          Walk-in: the <span className="tabular text-zinc-200">{formatClock(left)}</span> left is not kept (there is no
          renter record). Pick a renter next time to keep unused time.
        </p>
      )}
      <ModalActions>
        <button className="btn-ghost" onClick={onClose}>Cancel</button>
        <button className="btn-danger" onClick={confirm}>End session</button>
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

function Row({ k, v, warn, strong }: { k: string; v: string; warn?: boolean; strong?: boolean }) {
  return (
    <div className="flex items-center justify-between py-0.5">
      <span className={strong ? 'text-zinc-300' : 'text-zinc-500'}>{k}</span>
      <span className={`tabular ${strong ? 'font-semibold' : 'font-medium'} ${warn ? 'text-amber-300' : 'text-zinc-100'}`}>{v}</span>
    </div>
  );
}
