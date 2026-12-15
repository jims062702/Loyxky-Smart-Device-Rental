/**
 * Browser Unit Mode: a rental-unit account signed in on any browser (iPhone,
 * Android Chrome, tablet). SOFT lock only: see Settings → capability table.
 * Same command/event contract as the Android app.
 */
import { useCallback, useEffect, useRef, useState } from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import { collection, doc, onSnapshot, query, where } from 'firebase/firestore';
import { signOut, type User } from 'firebase/auth';
import { BellOff, Delete, Expand, KeyRound, LogOut, Pause, PlusCircle, ShieldAlert, Unlock, Volume2, X } from 'lucide-react';
import { auth, db } from '../lib/firebase';
import { useDocument } from '../hooks/useFirestore';
import { applyCommand, IDLE, loadUnit, REMIND_10_TEXT, REMIND_5_TEXT, saveUnit, tick, type Effect, type UnitState } from '../lib/engine';
import {
  ackCommand,
  addUnitPin,
  cacheUnitPins,
  cancelUnitPinSetup,
  clearUnitPins,
  hasPinCache,
  hasUnitPin,
  publishState,
  refreshPinCache,
  reportExpired,
  reportOwnerExtend,
  reportOwnerResume,
  reportOwnerUnlockOnly,
  verifyPin,
  type DeviceMeta,
} from '../lib/deviceSync';
import { webAlarm } from '../lib/alarm';
import { EXTEND_PRESETS, formatClock, formatDuration, formatPeso, priceFor } from '../lib/pricing';
import type { Command, Device, Renter } from '../lib/types';
import { PaidToggle } from '../components/ui';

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
        const { state: next, effects } = applyCommand(stateRef.current, c);
        applied.current = [...applied.current, c.id].slice(-100);
        commit(next);
        handleEffects(effects, next);
        if (c.type !== 'START' && c.type !== 'EXTEND') setBanner(null);
        ackCommand(metaRef.current, c.id, next);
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
          ? `🔒 BAYAD! · ${base}`
          : state.status === 'PAUSED'
            ? `⏸ Paused · ${base}`
            : `${base} — Available`;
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
    resume: () => {
      const { state: next } = applyCommand(stateRef.current, { type: 'RESUME' });
      commit(next);
      reportOwnerResume(metaRef.current, next);
      setOwnerOpen(false);
    },
  };

  return (
    <div className="relative min-h-screen overflow-hidden">
      {/* Base screen */}
      <div className="flex min-h-screen flex-col items-center justify-center gap-6 p-6 text-center">
        <div className="flex items-center gap-3">
          <img src="/logo.svg" alt="" className="h-12 w-12" />
          <div className="text-left">
            <div className="text-2xl font-black">LOYXKY</div>
            <div className="text-[10px] font-semibold tracking-[0.3em] text-slate-500">{meta.label}</div>
          </div>
        </div>

        {state.status === 'AVAILABLE' && (
          <div>
            <div className="text-3xl font-black text-emerald-300">Available</div>
            <p className="mt-2 text-slate-400">Waiting for the owner to start a session.</p>
          </div>
        )}
        {state.status === 'ACTIVE' && (
          <div>
            <div className="text-sm font-semibold tracking-widest text-slate-400">
              {state.isTestSession ? 'LOYXKY TEST MODE' : 'LOYXKY ACTIVE'}
            </div>
            <div className={`tabular font-mono text-6xl font-black sm:text-8xl ${remaining <= (state.isTestSession ? 30 : 600) ? 'text-amber-300' : 'text-white'}`}>
              {formatClock(remaining, state.isTestSession)}
            </div>
            <p className="mt-2 text-slate-400">
              {state.renterName}
              {!state.isTestSession && <> · Utang: <b className="text-amber-300">{formatPeso(renter.data?.total_utang ?? 0)}</b></>}
            </p>
          </div>
        )}

        <AnimatePresence>
          {banner && state.status === 'ACTIVE' && (
            <motion.div
              initial={{ opacity: 0, y: 10 }}
              animate={{ opacity: 1, y: 0 }}
              exit={{ opacity: 0 }}
              className={`flex max-w-md items-center gap-3 rounded-2xl border px-4 py-3 text-left ${
                banner.urgent ? 'border-red-400/50 bg-red-500/15 text-red-100' : 'border-amber-400/40 bg-amber-400/10 text-amber-100'
              }`}
            >
              <span className="flex-1 font-semibold">{banner.text}</span>
              <button onClick={() => setBanner(null)} aria-label="Dismiss"><X size={18} /></button>
            </motion.div>
          )}
        </AnimatePresence>

        <div className="flex flex-wrap justify-center gap-2">
          {!armed && (
            <button className="btn-warn" onClick={arm}><Volume2 size={16} /> Tap to enable alarm sound</button>
          )}
          <button className="btn-ghost" onClick={fullscreen}><Expand size={16} /> Full screen</button>
          <button className="btn-ghost" onClick={() => setOwnerOpen(true)}><KeyRound size={16} /> Owner</button>
        </div>
        <p className="flex max-w-sm items-start gap-2 text-left text-xs text-slate-500">
          <ShieldAlert size={14} className="mt-0.5 shrink-0" />
          Browser Unit Mode is a soft lock. For hard kiosk lock, max-volume alarm and anti-tamper, use the LOYXKY Android app.
        </p>
      </div>

      {/* Lock / pause overlay */}
      <AnimatePresence>
        {locked && (
          <motion.div
            className={`fixed inset-0 z-40 flex flex-col items-center justify-center gap-5 p-6 text-center ${
              state.status === 'LOCKED' ? 'bg-gradient-to-b from-red-700 via-red-900 to-ink-950' : 'bg-gradient-to-b from-amber-600/90 via-ink-900 to-ink-950'
            }`}
            initial={{ opacity: 0 }}
            animate={{ opacity: 1 }}
            exit={{ opacity: 0 }}
          >
            {state.status === 'LOCKED' ? (
              <>
                <motion.div animate={{ scale: [1, 1.08, 1] }} transition={{ repeat: Infinity, duration: 0.9 }} className="text-7xl font-black tracking-tight sm:text-8xl">
                  BAYAD!
                </motion.div>
                <p className="text-lg font-semibold text-red-100">
                  {state.lockReason === 'REMOTE' ? 'Gi-lock sa tag-iya ang unit.' : 'Nahuman na ang imong oras.'}
                </p>
                <p className="text-sm text-red-200/80">{state.renterName} · {meta.label}</p>
              </>
            ) : (
              <>
                <Pause size={56} />
                <div className="text-4xl font-black">Session Paused</div>
                <div className="tabular font-mono text-5xl font-black">{formatClock(remaining, state.isTestSession)}</div>
                <p className="text-amber-100">Time is frozen. The owner will resume your session.</p>
              </>
            )}
            {state.status === 'LOCKED' && !armed && (
              <button className="btn-warn" onClick={arm}><Volume2 size={16} /> Enable alarm sound</button>
            )}
            <button className="btn bg-white text-ink-950" onClick={() => setOwnerOpen(true)}>
              <KeyRound size={18} /> Owner Unlock
            </button>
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

  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/80 p-4 backdrop-blur">
      <div className="card w-full max-w-sm p-5">
        <div className="mb-4 flex items-center justify-between">
          <h2 className="flex items-center gap-2 font-bold"><KeyRound size={18} /> Owner {ok ? 'Controls' : 'PIN'}</h2>
          <button onClick={onClose} aria-label="Close"><X size={20} /></button>
        </div>

        {!ok ? (
          <>
            <p className="mb-3 text-center text-xs text-slate-400">This unit's Owner Unlock PIN (or the master PIN).</p>
            {!hasPinCache() && <p className="mb-3 text-xs text-amber-300">No PIN on this unit yet: ask the owner to tap "Setup Owner Unlock".</p>}
            <div className="mb-4 flex justify-center gap-2">
              {Array.from({ length: Math.max(4, pin.length) }).map((_, i) => (
                <span key={i} className={`h-3.5 w-3.5 rounded-full ${i < pin.length ? 'bg-brand-400' : 'bg-white/15'}`} />
              ))}
            </div>
            <div className="grid grid-cols-3 gap-2">
              {['1', '2', '3', '4', '5', '6', '7', '8', '9', '', '0', 'del'].map((k) =>
                k === '' ? (
                  <span key="blank" />
                ) : (
                  <button key={k} className="btn-ghost h-14 text-xl" onClick={() => press(k)} aria-label={k === 'del' ? 'Delete' : k}>
                    {k === 'del' ? <Delete size={20} /> : k}
                  </button>
                ),
              )}
            </div>
            <button
              className="btn-primary mt-3 w-full"
              disabled={pin.length < 4}
              onClick={async () => ((await verifyPin(pin)) ? setOk(true) : (setErr('Wrong PIN'), setPin('')))}
            >
              Unlock
            </button>
            {err && <p className="mt-2 text-center text-sm text-red-300">{err}</p>}
          </>
        ) : (
          <div className="space-y-4">
            {hasSession && (
              <div>
                <span className="label">{state.status === 'LOCKED' ? 'Extend & Continue' : 'Extend time'}</span>
                <div className="flex flex-wrap gap-2">
                  {(state.isTestSession ? [{ label: '+1m', seconds: 60 }, ...EXTEND_PRESETS] : EXTEND_PRESETS).map((p) => (
                    <button
                      key={p.label}
                      onClick={() => setSeconds(p.seconds)}
                      className={`rounded-lg border px-3 py-1.5 text-sm font-semibold ${seconds === p.seconds ? 'border-brand-400 bg-brand-400/15 text-brand-300' : 'border-white/10'}`}
                    >
                      {p.label}
                    </button>
                  ))}
                </div>
                {!state.isTestSession && <div className="mt-3"><PaidToggle paid={paid} onChange={setPaid} /></div>}
                <button className="btn-primary mt-3 w-full" onClick={() => actions.extend(seconds, paid)}>
                  <PlusCircle size={16} /> {state.status === 'LOCKED' ? 'Extend & Continue' : 'Extend'} +{formatDuration(seconds)} ·{' '}
                  {formatPeso(state.isTestSession ? 0 : priceFor(seconds))}
                </button>
              </div>
            )}
            {state.status === 'PAUSED' && (
              <button className="btn-ghost w-full" onClick={actions.resume}>Resume session</button>
            )}
            {state.status !== 'AVAILABLE' && (
              <button className="btn-ghost w-full" onClick={actions.unlockOnly}>
                <Unlock size={16} /> Unlock Only (End Session)
              </button>
            )}
            {state.alarmActive && (
              <button className="btn-warn w-full" onClick={actions.silence}><BellOff size={16} /> Silence Alarm</button>
            )}
            <button className="btn-ghost w-full" onClick={() => webAlarm.test(5000)}><Volume2 size={16} /> Test Alarm</button>
            <button
              className="btn-ghost w-full text-red-300"
              onClick={() => {
                localStorage.removeItem('loyxky.unit.v1');
                clearUnitPins();
                signOut(auth);
              }}
            >
              <LogOut size={16} /> Sign out this unit
            </button>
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
    verify: 'Enter an existing owner PIN',
    new: `New owner PIN: ${label}`,
    confirm: `Repeat the PIN for ${label}`,
    done: 'Saved',
  }[step];

  return (
    <div className="fixed inset-0 z-[60] flex items-center justify-center bg-ink-950/95 p-4 backdrop-blur">
      <div className="card w-full max-w-sm p-5 text-center">
        <KeyRound size={36} className="mx-auto text-brand-300" />
        <h2 className="mt-2 text-xl font-black">{title}</h2>
        <p className="mt-1 text-sm text-slate-400">
          Requested by the owner. Any of this unit's owner PINs unlocks it when it is locked or out of time, and is required to
          sign this unit out.
        </p>
        <div className="my-4 flex justify-center gap-2">
          {Array.from({ length: Math.max(4, pin.length) }).map((_, i) => (
            <span key={i} className={`h-3.5 w-3.5 rounded-full ${i < pin.length ? 'bg-brand-400' : 'bg-white/15'}`} />
          ))}
        </div>
        <div className="grid grid-cols-3 gap-2">
          {['1', '2', '3', '4', '5', '6', '7', '8', '9', '', '0', 'del'].map((k) =>
            k === '' ? (
              <span key="blank" />
            ) : (
              <button
                key={k}
                className="btn-ghost h-14 text-xl"
                aria-label={k === 'del' ? 'Delete' : k}
                onClick={() => setPin((p) => (k === 'del' ? p.slice(0, -1) : (p + k).slice(0, 8)))}
              >
                {k === 'del' ? <Delete size={20} /> : k}
              </button>
            ),
          )}
        </div>
        {err && <p className="mt-2 text-sm text-red-300">{err}</p>}
        <div className="mt-4 flex gap-2">
          <button className="btn-ghost flex-1" onClick={onCancel}>Cancel</button>
          <button className="btn-primary flex-1" disabled={pin.length < 4} onClick={next}>
            {step === 'confirm' ? 'Save PIN' : 'Next'}
          </button>
        </div>
      </div>
    </div>
  );
}
