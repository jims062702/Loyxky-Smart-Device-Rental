import { createContext, useCallback, useContext, useState, type ReactNode } from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import { CheckCircle2, CloudOff, Info, TriangleAlert, X } from 'lucide-react';
import { DURATION_PRESETS, formatDuration, formatPeso, priceFor } from '../lib/pricing';
import type { CommitResult } from '../lib/actions';

// ---------------------------------------------------------------- toasts

type ToastKind = 'success' | 'error' | 'info' | 'queued';
interface Toast {
  id: number;
  kind: ToastKind;
  text: string;
}
const ToastCtx = createContext<(kind: ToastKind, text: string) => void>(() => undefined);

export function ToastProvider({ children }: { children: ReactNode }) {
  const [toasts, setToasts] = useState<Toast[]>([]);
  const push = useCallback((kind: ToastKind, text: string) => {
    const id = Date.now() + Math.random();
    setToasts((t) => [...t, { id, kind, text }]);
    window.setTimeout(() => setToasts((t) => t.filter((x) => x.id !== id)), 4200);
  }, []);
  const icon = { success: CheckCircle2, error: TriangleAlert, info: Info, queued: CloudOff };
  const tone = {
    success: 'border-emerald-400/30 text-emerald-200',
    error: 'border-red-400/40 text-red-200',
    info: 'border-sky-400/30 text-sky-100',
    queued: 'border-amber-400/40 text-amber-100',
  };
  return (
    <ToastCtx.Provider value={push}>
      {children}
      <div className="pointer-events-none fixed inset-x-0 bottom-20 z-[100] flex flex-col items-center gap-2 px-4 md:bottom-6">
        <AnimatePresence>
          {toasts.map((t) => {
            const Icon = icon[t.kind];
            return (
              <motion.div
                key={t.id}
                initial={{ opacity: 0, y: 16, scale: 0.96 }}
                animate={{ opacity: 1, y: 0, scale: 1 }}
                exit={{ opacity: 0, y: 8 }}
                className={`pointer-events-auto flex max-w-md items-center gap-2 rounded-xl border bg-ink-800/95 px-4 py-3 text-sm shadow-xl backdrop-blur ${tone[t.kind]}`}
              >
                <Icon size={18} className="shrink-0" />
                <span>{t.text}</span>
              </motion.div>
            );
          })}
        </AnimatePresence>
      </div>
    </ToastCtx.Provider>
  );
}

export function useToast() {
  const push = useContext(ToastCtx);
  /** Runs an action and reports synced / queued-offline / error. */
  const run = useCallback(
    async (label: string, fn: () => Promise<CommitResult | unknown>) => {
      try {
        const r = await fn();
        if (r === 'queued') push('queued', `${label} — saved offline, will sync when online.`);
        else push('success', label);
        return true;
      } catch (e) {
        push('error', `${label} failed: ${(e as Error).message}`);
        return false;
      }
    },
    [push],
  );
  return { push, run };
}

// ---------------------------------------------------------------- modal

export function Modal({
  open,
  onClose,
  title,
  children,
  tone = 'default',
  wide = false,
}: {
  open: boolean;
  onClose: () => void;
  title: ReactNode;
  children: ReactNode;
  tone?: 'default' | 'danger';
  wide?: boolean;
}) {
  return (
    <AnimatePresence>
      {open && (
        <motion.div
          className="fixed inset-0 z-50 flex items-end justify-center bg-black/60 p-0 backdrop-blur-sm sm:items-center sm:p-4"
          initial={{ opacity: 0 }}
          animate={{ opacity: 1 }}
          exit={{ opacity: 0 }}
          onMouseDown={(e) => e.target === e.currentTarget && onClose()}
        >
          <motion.div
            role="dialog"
            aria-modal="true"
            initial={{ y: 40, opacity: 0 }}
            animate={{ y: 0, opacity: 1 }}
            exit={{ y: 30, opacity: 0 }}
            transition={{ type: 'spring', damping: 26, stiffness: 320 }}
            className={`max-h-[92vh] w-full overflow-y-auto rounded-t-3xl border bg-ink-850 p-5 shadow-2xl sm:rounded-3xl ${
              wide ? 'sm:max-w-2xl' : 'sm:max-w-lg'
            } ${tone === 'danger' ? 'border-red-500/30' : 'border-white/10'}`}
          >
            <div className="mb-4 flex items-start justify-between gap-4">
              <h2 className="text-lg font-bold">{title}</h2>
              <button onClick={onClose} className="rounded-lg p-1 text-slate-400 hover:bg-white/10" aria-label="Close">
                <X size={20} />
              </button>
            </div>
            {children}
          </motion.div>
        </motion.div>
      )}
    </AnimatePresence>
  );
}

export function ConfirmModal({
  open,
  title,
  body,
  confirmLabel,
  danger,
  onConfirm,
  onClose,
}: {
  open: boolean;
  title: string;
  body: ReactNode;
  confirmLabel: string;
  danger?: boolean;
  onConfirm: () => void;
  onClose: () => void;
}) {
  return (
    <Modal open={open} onClose={onClose} title={title} tone={danger ? 'danger' : 'default'}>
      <div className="text-sm text-slate-300">{body}</div>
      <div className="mt-6 flex justify-end gap-2">
        <button className="btn-ghost" onClick={onClose}>
          Cancel
        </button>
        <button
          className={danger ? 'btn-danger' : 'btn-primary'}
          onClick={() => {
            onConfirm();
            onClose();
          }}
        >
          {confirmLabel}
        </button>
      </div>
    </Modal>
  );
}

// ---------------------------------------------------------------- form bits

export function PaidToggle({ paid, onChange }: { paid: boolean; onChange: (v: boolean) => void }) {
  return (
    <div className="grid grid-cols-2 gap-1 rounded-xl border border-white/10 bg-ink-900 p-1" role="radiogroup">
      {[
        { v: true, label: 'Paid', cls: 'bg-emerald-500 text-ink-950' },
        { v: false, label: 'Unpaid (Add to Utang)', cls: 'bg-amber-400 text-ink-950' },
      ].map((o) => (
        <button
          key={String(o.v)}
          type="button"
          role="radio"
          aria-checked={paid === o.v}
          onClick={() => onChange(o.v)}
          className={`rounded-lg px-3 py-2 text-sm font-semibold transition ${
            paid === o.v ? o.cls : 'text-slate-400 hover:text-slate-200'
          }`}
        >
          {o.label}
        </button>
      ))}
    </div>
  );
}

export function DurationPicker({
  seconds,
  onChange,
  presets = DURATION_PRESETS,
  free = false,
}: {
  seconds: number;
  onChange: (s: number) => void;
  presets?: { label: string; seconds: number }[];
  free?: boolean;
}) {
  const h = Math.floor(seconds / 3600);
  const m = Math.round((seconds % 3600) / 60);
  const set = (hh: number, mm: number) => onChange(Math.max(0, hh) * 3600 + Math.min(59, Math.max(0, mm)) * 60);
  return (
    <div>
      <div className="flex flex-wrap gap-2">
        {presets.map((p) => (
          <button
            key={p.label}
            type="button"
            onClick={() => onChange(p.seconds)}
            className={`rounded-lg border px-3 py-1.5 text-sm font-semibold transition ${
              seconds === p.seconds
                ? 'border-brand-400 bg-brand-400/15 text-brand-300'
                : 'border-white/10 text-slate-300 hover:border-white/25'
            }`}
          >
            {p.label}
          </button>
        ))}
      </div>
      <div className="mt-3 grid grid-cols-2 gap-3">
        <label>
          <span className="label">Hours</span>
          <input className="input tabular" type="number" min={0} max={72} value={h} onChange={(e) => set(Number(e.target.value), m)} />
        </label>
        <label>
          <span className="label">Minutes</span>
          <input className="input tabular" type="number" min={0} max={59} value={m} onChange={(e) => set(h, Number(e.target.value))} />
        </label>
      </div>
      <p className="mt-2 text-sm text-slate-400">
        {formatDuration(seconds)} ={' '}
        <span className="font-semibold text-brand-300">{free ? '₱0.00 (test)' : formatPeso(priceFor(seconds))}</span>{' '}
        <span className="text-slate-500">@ ₱10.00 / hour</span>
      </p>
    </div>
  );
}

export function StatusBadge({ label }: { label: string }) {
  const map: Record<string, string> = {
    AVAILABLE: 'bg-emerald-400/15 text-emerald-300 ring-emerald-400/30',
    ACTIVE: 'bg-sky-400/15 text-sky-300 ring-sky-400/30',
    PAUSED: 'bg-amber-400/15 text-amber-300 ring-amber-400/30',
    LOCKED: 'bg-red-500/20 text-red-300 ring-red-400/40',
    EXPIRED: 'bg-red-500/20 text-red-300 ring-red-400/40',
  };
  return (
    <span className={`inline-flex items-center rounded-full px-2.5 py-0.5 text-[11px] font-bold tracking-wider ring-1 ${map[label] ?? 'bg-white/10 text-slate-300 ring-white/10'}`}>
      {label}
    </span>
  );
}

export function Empty({ icon, title, children }: { icon: ReactNode; title: string; children?: ReactNode }) {
  return (
    <div className="card flex flex-col items-center gap-2 px-6 py-12 text-center">
      <div className="text-slate-500">{icon}</div>
      <p className="font-semibold">{title}</p>
      {children && <div className="max-w-md text-sm text-slate-400">{children}</div>}
    </div>
  );
}
