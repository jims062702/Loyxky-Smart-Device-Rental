import { Component, createContext, useCallback, useContext, useEffect, useId, useState, type ErrorInfo, type InputHTMLAttributes, type ReactNode } from 'react';
import { AnimatePresence, motion, PresenceContext } from 'framer-motion';
import { CheckCircle2, CloudOff, Eye, EyeOff, Info, RotateCw, TriangleAlert, X } from 'lucide-react';
import { DURATION_PRESETS, formatDuration, formatPeso, priceFor } from '../lib/pricing';
import { setWriteErrorListener, withWriteLabel, type CommitResult } from '../lib/actions';

// ---------------------------------------------------------------- toasts

type ToastKind = 'success' | 'error' | 'info' | 'queued';
interface Toast {
  id: number;
  kind: ToastKind;
  text: string;
}
const ToastCtx = createContext<(kind: ToastKind, text: string) => void>(() => undefined);

const TOAST_ICON = { success: CheckCircle2, error: TriangleAlert, info: Info, queued: CloudOff };
const TOAST_TONE = {
  success: 'text-emerald-400',
  error: 'text-red-400',
  info: 'text-zinc-400',
  queued: 'text-amber-400',
};

export function ToastProvider({ children }: { children: ReactNode }) {
  const [toasts, setToasts] = useState<Toast[]>([]);
  const push = useCallback((kind: ToastKind, text: string) => {
    const id = Date.now() + Math.random();
    setToasts((t) => [...t, { id, kind, text }]);
    window.setTimeout(() => setToasts((t) => t.filter((x) => x.id !== id)), kind === 'error' ? 7000 : 4200);
  }, []);
  // Saves don't wait for the server (see lib/actions.ts). If the server refuses one later, Firestore undoes the
  // change on screen and we say so here.
  useEffect(() => {
    setWriteErrorListener((label, e) => {
      console.error('[LOYXKY] write refused', label, e);
      const why = (e as { code?: string }).code === 'permission-denied' ? 'the server refused it' : e.message;
      push('error', `Not saved: ${label ?? 'a change'} (${why}). It was undone.`);
    });
  }, [push]);
  return (
    <ToastCtx.Provider value={push}>
      {children}
      <div className="pointer-events-none fixed inset-x-0 bottom-20 z-[100] flex flex-col items-center gap-2 px-4 md:inset-x-auto md:bottom-5 md:right-5 md:items-end">
        <AnimatePresence>
          {toasts.map((t) => {
            const Icon = TOAST_ICON[t.kind];
            return (
              <motion.div
                key={t.id}
                layout
                initial={{ opacity: 0, y: 12, scale: 0.97 }}
                animate={{ opacity: 1, y: 0, scale: 1 }}
                exit={{ opacity: 0, scale: 0.97, transition: { duration: 0.12 } }}
                transition={{ type: 'spring', stiffness: 420, damping: 32 }}
                role="status"
                className="pointer-events-auto flex max-w-sm items-start gap-3 rounded-xl border border-white/10 bg-zinc-900/90 px-4 py-3 text-[13px] text-zinc-100 shadow-2xl shadow-black/60 backdrop-blur-xl"
              >
                <Icon size={16} className={`mt-px shrink-0 ${TOAST_TONE[t.kind]}`} />
                <span className="leading-5">{t.text}</span>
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
  /** Runs an action and reports it at once: saved / queued-offline / error. Never waits for the server. */
  const run = useCallback(
    async (label: string, fn: () => Promise<CommitResult | unknown>) => {
      try {
        const r = await withWriteLabel(label, fn);
        if (r === 'queued') push('queued', `${label}. Saved offline; it syncs when you're back online.`);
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

// ---------------------------------------------------------------- error boundary

/** Shows the error instead of a blank page if any screen crashes. */
export class ErrorBoundary extends Component<{ children: ReactNode }, { error: Error | null }> {
  state: { error: Error | null } = { error: null };

  static getDerivedStateFromError(error: Error) {
    return { error };
  }

  componentDidCatch(error: Error, info: ErrorInfo) {
    console.error('[LOYXKY] screen crashed', error, info.componentStack);
  }

  render() {
    if (!this.state.error) return this.props.children;
    return (
      <div className="flex min-h-screen items-center justify-center p-6">
        <div className="w-full max-w-md">
          <TriangleAlert size={20} className="text-red-400" />
          <h1 className="mt-3 text-base font-semibold">Something went wrong on this screen</h1>
          <p className="mt-1 text-sm text-zinc-500">Your data is safe. Reload to continue.</p>
          <pre className="mt-4 max-h-40 overflow-auto rounded-md border border-white/10 bg-ink-900 p-3 text-xs text-zinc-400">
            {this.state.error.message}
          </pre>
          <button className="btn-primary mt-4" onClick={() => window.location.reload()}>
            <RotateCw size={15} /> Reload
          </button>
        </div>
      </div>
    );
  }
}

// ---------------------------------------------------------------- layout bits

export function PageHeader({
  title,
  sub,
  eyebrow,
  actions,
}: {
  title: string;
  sub?: ReactNode;
  eyebrow?: ReactNode;
  actions?: ReactNode;
}) {
  return (
    <motion.div
      initial={{ opacity: 0, y: 6 }}
      animate={{ opacity: 1, y: 0 }}
      transition={{ duration: 0.35, ease: EASE }}
      className="flex flex-wrap items-end justify-between gap-4"
    >
      <div className="min-w-0">
        {eyebrow && <div className="eyebrow mb-2">{eyebrow}</div>}
        <h1 className="page-title">{title}</h1>
        {sub && <p className="page-sub">{sub}</p>}
      </div>
      {actions && <div className="flex flex-wrap items-center gap-2">{actions}</div>}
    </motion.div>
  );
}

export const EASE = [0.22, 1, 0.36, 1] as const;

/** Fade-and-rise for cards in a grid: pass the item's index for a gentle stagger. */
export const rise = (i = 0) => ({
  initial: { opacity: 0, y: 10 },
  animate: { opacity: 1, y: 0 },
  transition: { duration: 0.4, ease: EASE, delay: Math.min(i, 8) * 0.04 },
});

export interface Stat {
  label: string;
  value: ReactNode;
  sub?: ReactNode;
  tone?: string;
  icon?: ReactNode;
}

/** Stat tiles: label, big value, optional subline and icon. */
export function StatStrip({ items }: { items: Stat[] }) {
  return (
    <div className={`grid grid-cols-2 gap-3 ${items.length >= 4 ? 'lg:grid-cols-4' : 'lg:grid-cols-3'}`}>
      {items.map((t, i) => (
        <StatCard key={t.label} stat={t} index={i} />
      ))}
    </div>
  );
}

export function StatCard({ stat: t, index = 0, className = '' }: { stat: Stat; index?: number; className?: string }) {
  return (
    <motion.div {...rise(index)} className={`card min-w-0 p-4 sm:p-5 ${className}`}>
      <div className="flex items-start justify-between gap-3">
        <div className="truncate text-[13px] text-zinc-400">{t.label}</div>
        {t.icon && <div className="icon-tile -mr-1 -mt-1 h-8 w-8 text-zinc-400 [&_svg]:h-4 [&_svg]:w-4">{t.icon}</div>}
      </div>
      <div className={`tabular mt-3 truncate text-[26px] font-semibold leading-none tracking-[-0.02em] ${t.tone ?? 'text-white'}`}>
        {t.value}
      </div>
      {t.sub && <div className="mt-2 truncate text-xs text-zinc-500">{t.sub}</div>}
    </motion.div>
  );
}

// ---------------------------------------------------------------- modal

export function Modal({
  open,
  onClose,
  title,
  description,
  children,
  wide = false,
}: {
  open: boolean;
  onClose: () => void;
  title: ReactNode;
  description?: ReactNode;
  children: ReactNode;
  tone?: 'default' | 'danger';
  wide?: boolean;
}) {
  return (
    <AnimatePresence>
      {open && (
        <motion.div
          className="fixed inset-0 z-50 flex items-end justify-center bg-black/60 backdrop-blur-[6px] sm:items-center sm:p-4"
          initial={{ opacity: 0 }}
          animate={{ opacity: 1 }}
          // A closing modal stops catching clicks at once, so the page is never blocked by its fading backdrop.
          exit={{ opacity: 0, pointerEvents: 'none' }}
          transition={{ duration: 0.18 }}
          onMouseDown={(e) => e.target === e.currentTarget && onClose()}
        >
          <motion.div
            role="dialog"
            aria-modal="true"
            initial={{ opacity: 0, y: 16, scale: 0.98 }}
            animate={{ opacity: 1, y: 0, scale: 1 }}
            exit={{ opacity: 0, y: 8, scale: 0.98, transition: { duration: 0.12 } }}
            transition={{ type: 'spring', stiffness: 380, damping: 32 }}
            className={`card max-h-[92vh] w-full overflow-y-auto rounded-b-none p-6 !shadow-[0_30px_80px_-20px_rgba(0,0,0,0.9),inset_0_1px_0_rgba(255,255,255,0.06)] sm:rounded-2xl ${
              wide ? 'sm:max-w-xl' : 'sm:max-w-md'
            }`}
          >
            <div className="mb-5 flex items-start justify-between gap-4">
              <div>
                <h2 className="text-[17px] font-semibold tracking-[-0.01em] text-white">{title}</h2>
                {description && <p className="mt-1.5 text-[13px] leading-5 text-zinc-400">{description}</p>}
              </div>
              <button onClick={onClose} className="btn-icon -mr-1 -mt-1 h-8 w-8 shrink-0" aria-label="Close">
                <X size={16} />
              </button>
            </div>
            {children}
          </motion.div>
        </motion.div>
      )}
    </AnimatePresence>
  );
}

export function ModalActions({ children }: { children: ReactNode }) {
  return <div className="mt-6 flex flex-col-reverse gap-2 sm:flex-row sm:justify-end">{children}</div>;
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
    <Modal open={open} onClose={onClose} title={title}>
      <div className="text-sm leading-relaxed text-zinc-400 [&_b]:font-medium [&_b]:text-zinc-100">{body}</div>
      <ModalActions>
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
      </ModalActions>
    </Modal>
  );
}

// ---------------------------------------------------------------- form bits

export function Segmented<T extends string | boolean>({
  value,
  onChange,
  options,
  label,
}: {
  value: T;
  onChange: (v: T) => void;
  options: { value: T; label: ReactNode }[];
  label?: string;
}) {
  const group = useId();
  // The sliding highlight is a shared-layout animation (layoutId). Inside a closing modal, framer-motion waits for
  // it to "exit" and that never finishes, so the modal's invisible backdrop stayed on screen and blocked every
  // click. Taking the control out of the surrounding exit animation lets the modal unmount normally.
  return (
    <PresenceContext.Provider value={null}>
    <div className="well inline-flex p-1" role="radiogroup" aria-label={label}>
      {options.map((o) => {
        const on = value === o.value;
        return (
          <button
            key={String(o.value)}
            type="button"
            role="radio"
            aria-checked={on}
            onClick={() => onChange(o.value)}
            className={`relative flex h-8 items-center gap-1.5 rounded-lg px-3 text-[13px] font-medium transition-colors ${
              on ? 'text-white' : 'text-zinc-500 hover:text-zinc-200'
            }`}
          >
            {on && (
              <motion.span
                layoutId={`seg-${group}`}
                transition={{ type: 'spring', stiffness: 500, damping: 38 }}
                className="absolute inset-0 rounded-lg bg-white/[0.09] shadow-[inset_0_1px_0_rgba(255,255,255,0.08),0_1px_2px_rgba(0,0,0,0.4)] ring-1 ring-inset ring-white/[0.08]"
              />
            )}
            <span className="relative flex items-center gap-1.5">{o.label}</span>
          </button>
        );
      })}
    </div>
    </PresenceContext.Provider>
  );
}

export function PaidToggle({ paid, onChange }: { paid: boolean; onChange: (v: boolean) => void }) {
  return (
    <Segmented
      label="Payment"
      value={paid}
      onChange={onChange}
      options={[
        { value: true, label: <><Dot className="bg-emerald-400" /> Paid</> },
        { value: false, label: <><Dot className="bg-amber-400" /> Unpaid (add to utang)</> },
      ]}
    />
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
      <div className="flex flex-wrap gap-1.5">
        {presets.map((p) => (
          <button
            key={p.label}
            type="button"
            onClick={() => onChange(p.seconds)}
            className={`h-8 rounded-lg px-3 text-[13px] font-medium transition-all ${
              seconds === p.seconds
                ? 'bg-white text-zinc-950 shadow-[0_0_0_1px_rgba(255,255,255,0.2),0_6px_16px_-6px_rgba(255,255,255,0.25)]'
                : 'bg-white/[0.04] text-zinc-300 ring-1 ring-inset ring-white/[0.08] hover:bg-white/[0.08] hover:text-white'
            }`}
          >
            {p.label}
          </button>
        ))}
      </div>
      <div className="mt-3 flex items-end gap-2">
        <label className="w-24">
          <span className="label">Hours</span>
          <input className="input tabular" name="hours" type="number" min={0} max={72} value={h} onChange={(e) => set(Number(e.target.value), m)} />
        </label>
        <label className="w-24">
          <span className="label">Minutes</span>
          <input className="input tabular" name="minutes" type="number" min={0} max={59} value={m} onChange={(e) => set(h, Number(e.target.value))} />
        </label>
        <p className="tabular pb-2 text-sm text-zinc-500">
          {seconds === 0 ? (
            'Nothing added'
          ) : (
            <>
              {formatDuration(seconds)} = <span className="font-medium text-zinc-100">{free ? '₱0.00' : formatPeso(priceFor(seconds))}</span>
            </>
          )}
        </p>
      </div>
    </div>
  );
}

// ---------------------------------------------------------------- password field

/**
 * A password input with a show/hide eye button on the right. Hidden by default; `defaultVisible` starts it shown
 * (for generated passwords). `wrapperClassName` sizes the field; `className` styles the input itself.
 */
export function PasswordInput({
  defaultVisible = false,
  wrapperClassName = 'relative',
  className = 'input',
  ...props
}: Omit<InputHTMLAttributes<HTMLInputElement>, 'type'> & { defaultVisible?: boolean; wrapperClassName?: string }) {
  const [visible, setVisible] = useState(defaultVisible);
  return (
    <div className={wrapperClassName}>
      <input {...props} type={visible ? 'text' : 'password'} className={`${className} w-full pr-10`} />
      <button
        type="button"
        onClick={() => setVisible((v) => !v)}
        aria-label={visible ? 'Hide password' : 'Show password'}
        aria-pressed={visible}
        title={visible ? 'Hide password' : 'Show password'}
        className="absolute inset-y-0 right-0 grid w-10 place-items-center rounded-r-[10px] text-zinc-500 transition-colors hover:text-zinc-100 focus-visible:text-zinc-100 focus-visible:outline-none"
      >
        {visible ? <EyeOff size={16} /> : <Eye size={16} />}
      </button>
    </div>
  );
}

// ---------------------------------------------------------------- display bits

export const Dot = ({ className = '' }: { className?: string }) => (
  <span aria-hidden className={`inline-block h-1.5 w-1.5 shrink-0 rounded-full ${className}`} />
);

/** Status colours: also used by the dashboard's fleet bar, so they stay in one place. */
export const STATUS: Record<string, { text: string; dot: string; pill: string; live?: boolean }> = {
  AVAILABLE: { text: 'Available', dot: 'bg-emerald-400', pill: 'bg-emerald-400/10 text-emerald-300 ring-emerald-400/20' },
  ACTIVE: { text: 'Active', dot: 'bg-sky-400', pill: 'bg-sky-400/10 text-sky-300 ring-sky-400/25', live: true },
  PAUSED: { text: 'Paused', dot: 'bg-amber-400', pill: 'bg-amber-400/10 text-amber-300 ring-amber-400/20' },
  LOCKED: { text: 'Locked', dot: 'bg-red-500', pill: 'bg-red-500/10 text-red-300 ring-red-500/30', live: true },
  EXPIRED: { text: 'Time up', dot: 'bg-red-500', pill: 'bg-red-500/10 text-red-300 ring-red-500/30', live: true },
};

/** A dot that softly pulses: for things happening right now. */
export function LiveDot({ className = '', live = true }: { className?: string; live?: boolean }) {
  return (
    <span aria-hidden className="relative inline-flex h-1.5 w-1.5 shrink-0">
      {live && <span className={`absolute inset-0 animate-ping rounded-full opacity-60 ${className}`} />}
      <span className={`relative inline-block h-1.5 w-1.5 rounded-full ${className}`} />
    </span>
  );
}

export function StatusBadge({ label }: { label: string }) {
  const s = STATUS[label] ?? { text: label, dot: 'bg-zinc-500', pill: 'bg-white/5 text-zinc-300 ring-white/10' };
  return (
    <span className={`pill ${s.pill}`}>
      <LiveDot className={s.dot} live={!!s.live} />
      {s.text}
    </span>
  );
}

export function Empty({ icon, title, children }: { icon?: ReactNode; title: string; children?: ReactNode }) {
  return (
    <div className="flex flex-col items-center rounded-2xl border border-dashed border-white/[0.09] bg-white/[0.01] px-6 py-14 text-center">
      {icon && <div className="icon-tile mb-4 h-11 w-11 text-zinc-400 [&_svg]:h-5 [&_svg]:w-5">{icon}</div>}
      <p className="text-[15px] font-semibold text-zinc-100">{title}</p>
      {children && <div className="mt-1.5 max-w-sm text-[13px] leading-5 text-zinc-500">{children}</div>}
    </div>
  );
}
