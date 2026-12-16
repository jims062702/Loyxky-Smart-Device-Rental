/**
 * Browser Unit Mode: a rental-unit account signed in on any browser (iPhone,
 * Android Chrome, tablet). SOFT lock only: see Settings → capability table.
 * Same command/event contract as the Android app.
 */
import { useCallback, useEffect, useRef, useState } from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import { collection, doc, onSnapshot, query, where } from 'firebase/firestore';
import { signOut, type User } from 'firebase/auth';
import { BellOff, Delete, Expand, KeyRound, LogOut, Pause, Play, Unlock, Volume2, X } from 'lucide-react';
import { auth, db } from '../lib/firebase';
import { useDocument } from '../hooks/useFirestore';
import { applyCommand, IDLE, loadUnit, REMIND_10_TEXT, REMIND_5_TEXT, saveUnit, tick, type Effect, type UnitState } from '../lib/engine';
import {
  ackCommand,
  ackEndSession,
  addUnitPin,
  cacheUnitPins,
  cancelUnitPinSetup,
  clearUnitPins,
  hasPinCache,
  hasUnitPin,
  leftoverToSave,
  publishState,
  refreshPinCache,
  reportExpired,
  reportOwnerExtend,
  reportOwnerPause,
  reportOwnerResume,
  reportOwnerUnlockOnly,
  verifyPin,
  type DeviceMeta,
} from '../lib/deviceSync';
import { webAlarm } from '../lib/alarm';
import { EXTEND_PRESETS, formatClock, formatDuration, formatPeso, priceFor } from '../lib/pricing';
import type { Command, Device, Renter } from '../lib/types';
import { Dot, PaidToggle } from '../components/ui';
import Logo from '../components/Logo';

export default function UnitScreen({ user }: { user: User }) {
  const deviceDoc = useDocument<Device>(doc(db, 'devices', user.uid), [user.uid]);
  const meta: DeviceMeta = { id: user.uid, label: deviceDoc.data?.label ?? user.email ?? 'Unit' };
  const metaRef = useRef(meta);
  metaRef.current = meta;

  const initial = useRef(loadUnit());
  const [state, setState] = useState<UnitState>(initial.current.state);
  const stateRef = useRef(state);
  const applied = useRef<string[]>(initial.current.appliedIds);
  const [banner, setBanner] = useState<{ text: string; urgent: boolean } | null>(null);
  const [armed, setArmed] = useState(webAlarm.armed);
  const [ownerOpen, setOwnerOpen] = useState(false);

  const commit = useCallback((next: UnitState) => {
    stateRef.current = next;
    setState(next);
    saveUnit(next, applied.current);
  }, []);

  const handleEffects = useCallback((effects: Effect[], s: UnitState) => {
    for (const e of effects) {
      if (e === 'REMIND_10') {
        setBanner({ text: (s.isTestSession ? '[TEST] ' : '') + REMIND_10_TEXT, urgent: false });
        webAlarm.chime(false);
      } else if (e === 'REMIND_5') {
        setBanner({ text: (s.isTestSession ? '[TEST] ' : '') + REMIND_5_TEXT, urgent: true });
        webAlarm.chime(true);
      } else if (e === 'EXPIRED') {
        setBanner(null);
        reportExpired(metaRef.current, s);
      } else if (e === 'TEST_ALARM') {
        webAlarm.test(5000);
      }
    }
  }, []);

  // Local countdown from monotonic performance.now() deltas (immune to clock changes while open).
  useEffect(() => {
    let last = performance.now();
    const id = window.setInterval(() => {
      const now = performance.now();
      const { state: next, effects } = tick(stateRef.current, now - last);
      last = now;
      if (next !== stateRef.current) {
        stateRef.current = next;
        setState(next);
      }
      if (effects.length) {
        saveUnit(next, applied.current);
        handleEffects(effects, next);
      }
    }, 250);
    const persist = () => saveUnit(stateRef.current, applied.current);
    const saver = window.setInterval(persist, 5000);
    window.addEventListener('pagehide', persist);
    document.addEventListener('visibilitychange', persist);
    return () => {
      window.clearInterval(id);
      window.clearInterval(saver);
      window.removeEventListener('pagehide', persist);
      document.removeEventListener('visibilitychange', persist);
    };
  }, [handleEffects]);

  // Commands addressed to THIS unit only.
  useEffect(() => {
    const q = query(collection(db, 'devices', user.uid, 'commands'), where('processed', '==', false));
    return onSnapshot(q, (snap) => {
      const cmds = snap.docs
        .map((d) => ({ ...(d.data() as Command), id: d.id }))
        .sort((a, b) => (a.issuedAt?.toMillis() ?? 0) - (b.issuedAt?.toMillis() ?? 0));
      for (const c of cmds) {
        if (applied.current.includes(c.id)) {
          ackCommand(metaRef.current, c.id, stateRef.current, 'duplicate'); // applied before a crash: just ack
          continue;
        }
        const before = stateRef.current;
        const { state: next, effects } = applyCommand(before, c);
        applied.current = [...applied.current, c.id].slice(-100);
        commit(next);
        handleEffects(effects, next);
        if (c.type !== 'START' && c.type !== 'EXTEND') setBanner(null);
        if (c.type === 'UNLOCK_END') ackEndSession(metaRef.current, c.id, before, next, c.saveTime !== false);
        else ackCommand(metaRef.current, c.id, next);
      }
    });
  }, [user.uid, commit, handleEffects]);

  // Publish state once on open, and again whenever we reconnect (discrete "sync" event).
  const wasCached = useRef<boolean | null>(null);
  useEffect(() => {
    if (deviceDoc.loading || !deviceDoc.data) return;
    if (wasCached.current === null || (wasCached.current && !deviceDoc.fromCache)) {
      publishState(metaRef.current, stateRef.current);
      refreshPinCache();
    }
    wasCached.current = deviceDoc.fromCache;
  }, [deviceDoc.loading, deviceDoc.fromCache, deviceDoc.data]);

  // This unit's owner PIN hashes (restored from the device doc after a re-login).
  useEffect(() => {
    if (deviceDoc.data) cacheUnitPins(deviceDoc.data.unlockPins, !deviceDoc.fromCache);
  }, [deviceDoc.data, deviceDoc.fromCache]);
  const setupRequested = deviceDoc.data?.unlockSetup?.status === 'REQUESTED' && state.status === 'AVAILABLE';
  const setupLabel = deviceDoc.data?.unlockSetup?.label || 'Owner';

  // Alarm follows state.
  useEffect(() => {
    if (state.alarmActive) webAlarm.start();
    else if (webAlarm.isActive) webAlarm.stop();
  }, [state.alarmActive]);

  // Tab title countdown (the browser's stand-in for a sticky notification).
  useEffect(() => {
    const base = 'LOYXKY';
    document.title =
      state.status === 'ACTIVE'
        ? `${formatClock(state.remainingMs / 1000, state.isTestSession)} left · ${base}`
        : state.status === 'LOCKED'
          ? `BAYAD! · ${base}`
          : state.status === 'PAUSED'
            ? `Paused · ${base}`
            : `Available · ${base}`;
  }, [state]);

  const renter = useDocument<Renter>(state.renterId ? doc(db, 'renters', state.renterId) : null, [state.renterId]);
  const remaining = state.remainingMs / 1000;
  const locked = state.status === 'LOCKED' || state.status === 'PAUSED';

  const arm = async () => setArmed(await webAlarm.arm());
  const fullscreen = () => document.documentElement.requestFullscreen?.().catch(() => undefined);

  // ---- owner actions (after PIN) ----
  const owner = {
    extend: (seconds: number, paid: boolean) => {
      const before = stateRef.current;
      const { state: next } = applyCommand(before, { type: 'EXTEND', addSeconds: seconds });
      commit(next);
      reportOwnerExtend(metaRef.current, before, next, seconds, paid);
      setOwnerOpen(false);
    },
    unlockOnly: () => {
      const before = stateRef.current;
      commit({ ...IDLE });
      reportOwnerUnlockOnly(metaRef.current, before, { ...IDLE });
      setOwnerOpen(false);
    },
    silence: () => {
      const next = { ...stateRef.current, alarmActive: false };
      commit(next);
      publishState(metaRef.current, next);
    },
    pause: () => {
      const { state: next } = applyCommand(stateRef.current, { type: 'PAUSE' });
      commit(next);
      reportOwnerPause(metaRef.current, next);
      setOwnerOpen(false);
    },
    resume: () => {
      const { state: next } = applyCommand(stateRef.current, { type: 'RESUME' });
      commit(next);
      reportOwnerResume(metaRef.current, next);
      setOwnerOpen(false);
    },
  };

  const low = remaining <= (state.isTestSession ? 30 : 600);

  return (
    <div className="relative min-h-screen overflow-hidden">
      <div className="flex min-h-screen flex-col items-center justify-center gap-8 p-6 text-center">
        <div className="flex items-center gap-2.5 text-sm">
          <Logo className="h-8 w-8" />
          <span className="font-semibold tracking-tight">LOYXKY</span>
          <span className="text-zinc-500">{meta.label}</span>
        </div>

        {state.status === 'AVAILABLE' && (
          <div>
            <div className="flex items-center justify-center gap-2.5 text-2xl font-semibold">
              <Dot className="h-2 w-2 bg-emerald-400" /> Available
            </div>
            <p className="mt-2 text-sm text-zinc-500">Waiting for the owner to start a session.</p>
          </div>
        )}
        {state.status === 'ACTIVE' && (
          <div>
            <div className="text-sm text-zinc-500">{state.isTestSession ? 'Test session · time left' : 'Time left'}</div>
            <div className={`tabular mt-1 text-7xl font-semibold tracking-tight sm:text-9xl ${low ? 'text-amber-300' : 'text-zinc-50'}`}>
              {formatClock(remaining, state.isTestSession)}
            </div>
            <p className="mt-3 text-sm text-zinc-400">
              {state.renterName}
              {!state.isTestSession && (
                <>
                  {' '}· Utang <span className="tabular text-zinc-100">{formatPeso(renter.data?.total_utang ?? 0)}</span>
                </>
              )}
            </p>
          </div>
        )}

        <AnimatePresence>
          {banner && state.status === 'ACTIVE' && (
            <motion.div
              initial={{ opacity: 0, y: 6 }}
              animate={{ opacity: 1, y: 0 }}
              exit={{ opacity: 0 }}
              className={`flex w-full max-w-md items-center gap-3 rounded-md border px-4 py-2.5 text-left text-sm ${
                banner.urgent ? 'border-red-500/40 text-red-200' : 'border-amber-400/30 text-amber-100'
              }`}
            >
              <span className="flex-1">{banner.text}</span>
              <button className="btn-icon" onClick={() => setBanner(null)} aria-label="Dismiss">
                <X size={15} />
              </button>
            </motion.div>
          )}
        </AnimatePresence>

        <div className="flex flex-wrap justify-center gap-2">
          {!armed && (
            <button className="btn-primary" onClick={arm}>
              <Volume2 size={15} /> Turn on alarm sound
            </button>
          )}
          <button className="btn-ghost" onClick={fullscreen}>
            <Expand size={15} /> Full screen
          </button>
          <button className="btn-ghost" onClick={() => setOwnerOpen(true)}>
            <KeyRound size={15} /> Owner
          </button>
        </div>
        <p className="max-w-sm text-xs text-zinc-600">
          Browser mode is a soft lock. For a full lock, the max-volume alarm and tamper protection, use the LOYXKY Android
          app.
        </p>
      </div>

      <AnimatePresence>
        {locked && (
          <motion.div
            className={`fixed inset-0 z-40 flex flex-col items-center justify-center gap-6 p-6 text-center ${
              state.status === 'LOCKED' ? 'bg-red-700' : 'bg-ink-950'
            }`}
            initial={{ opacity: 0 }}
            animate={{ opacity: 1 }}
            exit={{ opacity: 0 }}
          >
            {state.status === 'LOCKED' ? (
              <>
                <div className="text-7xl font-bold tracking-tight text-white sm:text-9xl">BAYAD!</div>
                <p className="text-lg text-red-50">
                  {state.lockReason === 'REMOTE' ? 'Gi-lock sa tag-iya ang unit.' : 'Nahuman na ang imong oras.'}
                </p>
                <p className="text-sm text-red-200">
                  {state.renterName} · {meta.label}
                </p>
              </>
            ) : (
              <>
                <div className="flex items-center gap-2 text-sm text-amber-300">
                  <Pause size={15} /> Paused
                </div>
                <div className="tabular text-7xl font-semibold tracking-tight sm:text-8xl">
                  {formatClock(remaining, state.isTestSession)}
                </div>
                <p className="text-sm text-zinc-400">Time is frozen. The owner will resume your session.</p>
              </>
            )}
            <div className="flex flex-wrap justify-center gap-2">
              {state.status === 'LOCKED' && !armed && (
                <button className="btn border border-white/30 text-white hover:bg-white/10" onClick={arm}>
                  <Volume2 size={15} /> Turn on alarm sound
                </button>
              )}
              <button className="btn bg-white text-zinc-900 hover:bg-zinc-200" onClick={() => setOwnerOpen(true)}>
                <KeyRound size={15} /> Owner unlock
              </button>
            </div>
          </motion.div>
        )}
      </AnimatePresence>

      <OwnerPanel open={ownerOpen} state={state} onClose={() => setOwnerOpen(false)} actions={owner} />
      <SetupPinOverlay
        open={setupRequested}
        label={setupLabel}
        onSave={(pin) => addUnitPin(metaRef.current, pin, setupLabel)}
        onCancel={() => cancelUnitPinSetup(metaRef.current)}
      />
    </div>
  );
}

// ---------------------------------------------------------------- keypad

const KEYS = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '', '0', 'del'];

function PinDots({ length }: { length: number }) {
  return (
    <div className="flex justify-center gap-2.5" aria-hidden>
      {Array.from({ length: Math.max(4, length) }).map((_, i) => (
        <span key={i} className={`h-2.5 w-2.5 rounded-full ${i < length ? 'bg-zinc-100' : 'bg-white/15'}`} />
      ))}
    </div>
  );
}

function Keypad({ onKey }: { onKey: (k: string) => void }) {
  return (
    <div className="grid grid-cols-3 gap-2">
      {KEYS.map((k) =>
        k === '' ? (
          <span key="blank" />
        ) : (
          <button
            key={k}
            type="button"
            className="flex h-14 items-center justify-center rounded-md bg-white/[0.04] text-xl transition-colors hover:bg-white/[0.08] active:bg-white/[0.12]"
            onClick={() => onKey(k)}
            aria-label={k === 'del' ? 'Delete' : k}
          >
            {k === 'del' ? <Delete size={20} /> : k}
          </button>
        ),
      )}
    </div>
  );
}

// ---------------------------------------------------------------- owner panel

function OwnerPanel({
  open,
  state,
  onClose,
  actions,
}: {
  open: boolean;
  state: UnitState;
  onClose: () => void;
  actions: {
    extend: (s: number, paid: boolean) => void;
    unlockOnly: () => void;
    silence: () => void;
    pause: () => void;
    resume: () => void;
  };
}) {
  const [pin, setPin] = useState('');
  const [ok, setOk] = useState(false);
  const [err, setErr] = useState('');
  const [seconds, setSeconds] = useState(3600);
  const [paid, setPaid] = useState(true);

  useEffect(() => {
    if (!open) {
      setPin('');
      setOk(false);
      setErr('');
      setSeconds(state.isTestSession ? 60 : 3600);
      setPaid(true);
    }
  }, [open, state.isTestSession]);

  const press = async (k: string) => {
    setErr('');
    const next = k === 'del' ? pin.slice(0, -1) : (pin + k).slice(0, 8);
    setPin(next);
    if (next.length >= 4 && (await verifyPin(next))) setOk(true);
  };

  if (!open) return null;
  const hasSession = Boolean(state.sessionId) && state.status !== 'AVAILABLE';

  const presets = state.isTestSession ? [{ label: '+1m', seconds: 60 }, ...EXTEND_PRESETS] : EXTEND_PRESETS;

  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/70 p-4">
      <div className="card w-full max-w-sm p-5">
        <div className="mb-5 flex items-center justify-between">
          <h2 className="text-base font-semibold">{ok ? 'Owner controls' : 'Owner PIN'}</h2>
          <button className="btn-icon" onClick={onClose} aria-label="Close">
            <X size={16} />
          </button>
        </div>

        {!ok ? (
          <>
            <p className="mb-4 text-center text-[13px] text-zinc-500">Enter one of this phone's owner PINs, or the master PIN.</p>
            {!hasPinCache() && (
              <p className="mb-4 rounded-md border border-amber-400/30 px-3 py-2 text-xs text-amber-200">
                This phone has no owner PIN yet. Add one from Devices on the admin site.
              </p>
            )}
            <PinDots length={pin.length} />
            <div className="mt-5">
              <Keypad onKey={press} />
            </div>
            <button
              className="btn-primary mt-3 w-full"
              disabled={pin.length < 4}
              onClick={async () => ((await verifyPin(pin)) ? setOk(true) : (setErr('Wrong PIN'), setPin('')))}
            >
              Unlock
            </button>
            {err && <p className="mt-2 text-center text-sm text-red-400">{err}</p>}
          </>
        ) : (
          <div className="space-y-4">
            {hasSession && (
              <div>
                <span className="label">{state.status === 'LOCKED' ? 'Add time and continue' : 'Add time'}</span>
                <div className="flex flex-wrap gap-1.5">
                  {presets.map((p) => (
                    <button
                      key={p.label}
                      type="button"
                      onClick={() => setSeconds(p.seconds)}
                      className={`h-8 rounded-md border px-3 text-[13px] font-medium transition-colors ${
                        seconds === p.seconds ? 'border-zinc-100 bg-zinc-100 text-zinc-900' : 'border-white/10 text-zinc-300 hover:border-white/20'
                      }`}
                    >
                      {p.label}
                    </button>
                  ))}
                </div>
                {!state.isTestSession && (
                  <div className="mt-3">
                    <PaidToggle paid={paid} onChange={setPaid} />
                  </div>
                )}
                <button className="btn-primary mt-3 w-full" onClick={() => actions.extend(seconds, paid)}>
                  Add {formatDuration(seconds)} · {formatPeso(state.isTestSession ? 0 : priceFor(seconds))}
                </button>
              </div>
            )}
            <div className={`space-y-2 ${hasSession ? 'border-t border-white/[0.06] pt-4' : ''}`}>
              {state.status === 'ACTIVE' && (
                <button className="btn-ghost w-full" onClick={actions.pause}>
                  <Pause size={15} /> Pause (time stops)
                </button>
              )}
              {state.status === 'PAUSED' && (
                <button className="btn-ghost w-full" onClick={actions.resume}>
                  <Play size={15} /> Resume
                </button>
              )}
              {state.status !== 'AVAILABLE' && (
                <button className="btn-ghost w-full" onClick={actions.unlockOnly}>
                  <Unlock size={15} /> End session
                  {leftoverToSave(state) > 0 && <span className="text-zinc-500">· time left is saved</span>}
                </button>
              )}
              {state.alarmActive && (
                <button className="btn-ghost w-full" onClick={actions.silence}>
                  <BellOff size={15} /> Silence alarm
                </button>
              )}
              <button className="btn-ghost w-full" onClick={() => webAlarm.test(5000)}>
                <Volume2 size={15} /> Test alarm
              </button>
              <button
                className="btn-quiet w-full text-red-400 hover:text-red-300"
                onClick={() => {
                  localStorage.removeItem('loyxky.unit.v1');
                  clearUnitPins();
                  signOut(auth);
                }}
              >
                <LogOut size={15} /> Sign out this phone
              </button>
            </div>
          </div>
        )}
      </div>
    </div>
  );
}

// ---------------------------------------------------------------- Setup Owner Unlock PIN

/**
 * Shown on THIS unit when the admin taps "Setup Owner Unlock" for it. The owner types the
 * PIN here, on the rental phone. If a PIN already exists, it must be entered first, so a
 * renter can never replace it.
 */
function SetupPinOverlay({
  open,
  label,
  onSave,
  onCancel,
}: {
  open: boolean;
  label: string;
  onSave: (pin: string) => Promise<void>;
  onCancel: () => void;
}) {
  const [step, setStep] = useState<'verify' | 'new' | 'confirm' | 'done'>('new');
  const [pin, setPin] = useState('');
  const [first, setFirst] = useState('');
  const [err, setErr] = useState('');

  useEffect(() => {
    if (open) {
      setStep(hasUnitPin() ? 'verify' : 'new');
      setPin('');
      setFirst('');
      setErr('');
    }
  }, [open]);

  if (!open) return null;

  const next = async () => {
    setErr('');
    if (step === 'verify') {
      if (await verifyPin(pin)) setStep('new');
      else setErr('Wrong PIN');
    } else if (step === 'new') {
      if (pin.length < 4) return setErr('Use 4–8 digits');
      setFirst(pin);
      setStep('confirm');
    } else if (step === 'confirm') {
      if (pin !== first) {
        setErr('PINs do not match, try again');
        setStep('new');
      } else {
        await onSave(pin);
        setStep('done');
      }
    }
    setPin('');
  };

  const title = {
    verify: 'Enter a current owner PIN first',
    new: label ? `New PIN for ${label}` : 'New owner PIN',
    confirm: 'Enter the same PIN again',
    done: 'Saved',
  }[step];

  return (
    <div className="fixed inset-0 z-[60] flex items-center justify-center bg-ink-950 p-4">
      <div className="w-full max-w-sm text-center">
        <p className="text-xs text-zinc-500">Owner PIN setup, requested from the admin</p>
        <h2 className="mt-2 text-lg font-semibold">{title}</h2>
        <p className="mx-auto mt-1 max-w-xs text-[13px] text-zinc-500">
          Any owner PIN unlocks this phone when it's locked, and is needed to sign it out.
        </p>
        <div className="my-6">
          <PinDots length={pin.length} />
        </div>
        <Keypad onKey={(k) => setPin((p) => (k === 'del' ? p.slice(0, -1) : (p + k).slice(0, 8)))} />
        {err && <p className="mt-3 text-sm text-red-400">{err}</p>}
        <div className="mt-4 flex gap-2">
          <button className="btn-ghost flex-1" onClick={onCancel}>
            Cancel
          </button>
          <button className="btn-primary flex-1" disabled={pin.length < 4} onClick={next}>
            {step === 'confirm' ? 'Save PIN' : 'Next'}
          </button>
        </div>
      </div>
    </div>
  );
}
