import { useState, type FormEvent } from 'react';
import { createUserWithEmailAndPassword, signInWithEmailAndPassword, signOut } from 'firebase/auth';
import { motion } from 'framer-motion';
import { ArrowRight, KeyRound, Loader2, Lock, Mail, QrCode, Timer, TriangleAlert } from 'lucide-react';
import { EASE, PasswordInput } from '../components/ui';
import Logo from '../components/Logo';
import { auth, firebaseConfigured } from '../lib/firebase';
import { claimOwner } from '../lib/actions';

function friendly(e: unknown): string {
  const code = (e as { code?: string }).code ?? '';
  if (code.includes('invalid-credential') || code.includes('wrong-password') || code.includes('user-not-found'))
    return 'Wrong email or password.';
  if (code.includes('email-already-in-use')) return 'That email is already registered — sign in instead.';
  if (code.includes('weak-password')) return 'Password must be at least 6 characters.';
  if (code.includes('network-request-failed')) return 'No internet connection. The first sign-in needs to be online.';
  if (code.includes('permission-denied')) return 'An owner account already exists for this LOYXKY project.';
  return (e as Error).message ?? 'Something went wrong.';
}

export default function Login({ onSignedIn }: { onSignedIn?: () => void }) {
  const [mode, setMode] = useState<'signin' | 'setup'>('signin');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [confirm, setConfirm] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    setError('');
    setBusy(true);
    try {
      if (mode === 'signin') {
        await signInWithEmailAndPassword(auth, email.trim(), password);
      } else {
        if (password !== confirm) throw new Error('Passwords do not match.');
        const cred = await createUserWithEmailAndPassword(auth, email.trim(), password);
        try {
          await claimOwner(cred.user);
        } catch (err) {
          // Owner already claimed → remove the stray account.
          await cred.user.delete().catch(() => signOut(auth));
          throw err;
        }
      }
      onSignedIn?.();
    } catch (err) {
      setError(friendly(err));
    } finally {
      setBusy(false);
    }
  };

  const setup = mode === 'setup';
  return (
    <div className="grid min-h-screen lg:grid-cols-[1.05fr_1fr]">
      {/* Brand side (large screens) */}
      <aside className="relative hidden overflow-hidden border-r border-white/[0.06] lg:flex lg:flex-col lg:justify-between lg:p-12">
        <div className="pointer-events-none absolute inset-0 bg-[radial-gradient(700px_420px_at_20%_10%,rgba(45,212,191,0.13),transparent_70%),radial-gradient(600px_400px_at_90%_90%,rgba(56,189,248,0.07),transparent_70%)]" />
        <div className="pointer-events-none absolute inset-0 opacity-[0.35] [background-image:linear-gradient(rgba(255,255,255,0.035)_1px,transparent_1px),linear-gradient(90deg,rgba(255,255,255,0.035)_1px,transparent_1px)] [background-size:48px_48px] [mask-image:radial-gradient(ellipse_at_30%_30%,black,transparent_75%)]" />

        <div className="relative flex items-center gap-3">
          <Logo className="h-12 w-12" glow />
          <div className="leading-tight">
            <div className="text-[16px] font-semibold tracking-[-0.01em]">LOYXKY</div>
            <div className="text-[11px] tracking-[0.2em] text-zinc-500">SMART DEVICE RENTAL</div>
          </div>
        </div>

        <div className="relative max-w-md">
          <h2 className="text-[40px] font-semibold leading-[1.08] tracking-[-0.035em] text-white">
            Every rental phone,
            <br />
            <span className="text-zinc-500">on one screen.</span>
          </h2>
          <ul className="mt-10 space-y-5">
            {[
              [Timer, 'Live countdown on every phone', 'Each phone counts down even when it is offline.'],
              [Lock, 'Locks itself at zero', 'The kiosk lock and the "Bayad!" alarm start on their own.'],
              [QrCode, 'Sign in with a QR code', 'No typing emails or passwords on rental phones.'],
            ].map(([Icon, title, text]) => {
              const I = Icon as typeof Timer;
              return (
                <li key={title as string} className="flex gap-4">
                  <div className="icon-tile h-9 w-9 text-brand-300">
                    <I size={17} />
                  </div>
                  <div>
                    <div className="text-[14px] font-medium text-zinc-100">{title as string}</div>
                    <div className="mt-0.5 text-[13px] text-zinc-500">{text as string}</div>
                  </div>
                </li>
              );
            })}
          </ul>
        </div>

        <div className="relative text-xs text-zinc-600">₱10 per hour · billed per minute · works offline</div>
      </aside>

      {/* Form side */}
      <main className="flex items-center justify-center p-6">
        <motion.div
          initial={{ opacity: 0, y: 12 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ duration: 0.45, ease: EASE }}
          className="w-full max-w-[400px]"
        >
          <div className="mb-8 flex items-center gap-3.5 lg:hidden">
            <Logo className="h-14 w-14" glow />
            <div className="leading-tight">
              <div className="text-[17px] font-semibold tracking-[-0.01em]">LOYXKY</div>
              <div className="text-[10.5px] tracking-[0.2em] text-zinc-500">SMART DEVICE RENTAL</div>
            </div>
          </div>

          <div className="card p-7 sm:p-8">
            <h1 className="text-[22px] font-semibold tracking-[-0.02em] text-white">
              {setup ? 'Create the owner account' : 'Welcome back'}
            </h1>
            <p className="mt-1.5 text-[13px] text-zinc-400">
              {setup ? 'The first account becomes the owner of this shop.' : 'Sign in with your owner account or a rental phone account.'}
            </p>

            {!firebaseConfigured && (
              <div className="mt-5 flex gap-2 rounded-xl border border-amber-400/25 bg-amber-400/[0.06] p-3 text-[13px] text-amber-200">
                <TriangleAlert size={16} className="mt-0.5 shrink-0" />
                <span>
                  Firebase isn't set up yet. Fill in <code>web/.env</code> and restart.
                </span>
              </div>
            )}

            <form onSubmit={submit} className="mt-7 space-y-4">
              <label className="block">
                <span className="label">Email</span>
                <div className="relative">
                  <Mail size={16} className="pointer-events-none absolute left-3 top-1/2 -translate-y-1/2 text-zinc-500" />
                  <input className="input h-11 pl-10" name="email" type="email" autoComplete="username" placeholder="you@example.com" required value={email} onChange={(e) => setEmail(e.target.value)} />
                </div>
              </label>
              <label className="block">
                <span className="label">Password</span>
                <div className="relative">
                  <KeyRound size={16} className="pointer-events-none absolute left-3 top-1/2 z-10 -translate-y-1/2 text-zinc-500" />
                  <PasswordInput className="input h-11 pl-10" name="password" autoComplete={setup ? 'new-password' : 'current-password'} placeholder="••••••••" required minLength={6} value={password} onChange={(e) => setPassword(e.target.value)} />
                </div>
              </label>
              {setup && (
                <label className="block">
                  <span className="label">Confirm password</span>
                  <div className="relative">
                    <KeyRound size={16} className="pointer-events-none absolute left-3 top-1/2 z-10 -translate-y-1/2 text-zinc-500" />
                    <PasswordInput className="input h-11 pl-10" name="confirmPassword" autoComplete="new-password" placeholder="••••••••" required minLength={6} value={confirm} onChange={(e) => setConfirm(e.target.value)} />
                  </div>
                </label>
              )}
              {error && (
                <p className="flex items-start gap-2 rounded-xl border border-red-500/25 bg-red-500/[0.06] px-3 py-2.5 text-[13px] text-red-300">
                  <TriangleAlert size={15} className="mt-0.5 shrink-0" /> {error}
                </p>
              )}
              <button className="btn-primary h-11 w-full text-[14px]" disabled={busy || !firebaseConfigured}>
                {busy ? <Loader2 size={16} className="animate-spin" /> : null}
                {busy ? 'Please wait' : setup ? 'Create owner account' : 'Sign in'}
                {!busy && <ArrowRight size={16} />}
              </button>
            </form>

            {setup && <p className="mt-4 text-xs text-zinc-500">The master unlock PIN starts as 1234. Change it in Settings.</p>}
          </div>

          <button
            type="button"
            className="mx-auto mt-6 block text-[13px] text-zinc-500 transition-colors hover:text-zinc-200"
            onClick={() => {
              setMode(setup ? 'signin' : 'setup');
              setError('');
            }}
          >
            {setup ? 'Back to sign in' : 'First time here? Set up the owner account'}
          </button>
        </motion.div>
      </main>
    </div>
  );
}
