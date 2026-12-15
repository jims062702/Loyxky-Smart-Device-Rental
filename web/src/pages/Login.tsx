import { useState, type FormEvent } from 'react';
import { motion } from 'framer-motion';
import { createUserWithEmailAndPassword, signInWithEmailAndPassword, signOut } from 'firebase/auth';
import { KeyRound, LogIn, ShieldPlus, TriangleAlert } from 'lucide-react';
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

  return (
    <div className="flex min-h-screen items-center justify-center p-4">
      <motion.div
        initial={{ opacity: 0, y: 16 }}
        animate={{ opacity: 1, y: 0 }}
        className="card w-full max-w-md p-6 sm:p-8"
      >
        <div className="mb-6 flex items-center justify-center gap-4">
          <img src="/logo.svg" alt="" className="h-14 w-14" />
          <div>
            <div className="text-3xl font-black tracking-tight">LOYXKY</div>
            <div className="text-[10px] font-semibold tracking-[0.3em] text-slate-400">SMART DEVICE RENTAL</div>
          </div>
        </div>

        {!firebaseConfigured && (
          <div className="mb-4 flex gap-2 rounded-xl border border-amber-400/40 bg-amber-400/10 p-3 text-sm text-amber-100">
            <TriangleAlert size={18} className="mt-0.5 shrink-0" />
            <span>
              Firebase is not configured. Fill in <code>web/.env</code> (or set the
              VITE_FIREBASE_* variables in Vercel) and rebuild.
            </span>
          </div>
        )}

        <div className="mb-5 grid grid-cols-2 gap-1 rounded-xl bg-ink-900 p-1">
          {(['signin', 'setup'] as const).map((m) => (
            <button
              key={m}
              type="button"
              onClick={() => {
                setMode(m);
                setError('');
              }}
              className={`rounded-lg py-2 text-sm font-semibold ${mode === m ? 'bg-white/10 text-white' : 'text-slate-400'}`}
            >
              {m === 'signin' ? 'Sign in' : 'First-time owner setup'}
            </button>
          ))}
        </div>

        <form onSubmit={submit} className="space-y-4">
          <label className="block">
            <span className="label">Email</span>
            <input className="input" type="email" autoComplete="username" required value={email} onChange={(e) => setEmail(e.target.value)} placeholder="owner@example.com" />
          </label>
          <label className="block">
            <span className="label">Password</span>
            <input className="input" type="password" autoComplete={mode === 'signin' ? 'current-password' : 'new-password'} required minLength={6} value={password} onChange={(e) => setPassword(e.target.value)} />
          </label>
          {mode === 'setup' && (
            <label className="block">
              <span className="label">Confirm password</span>
              <input className="input" type="password" autoComplete="new-password" required minLength={6} value={confirm} onChange={(e) => setConfirm(e.target.value)} />
            </label>
          )}
          {error && <p className="rounded-lg bg-red-500/10 px-3 py-2 text-sm text-red-300">{error}</p>}
          <button className="btn-primary w-full py-3" disabled={busy || !firebaseConfigured}>
            {mode === 'signin' ? <LogIn size={18} /> : <ShieldPlus size={18} />}
            {busy ? 'Please wait…' : mode === 'signin' ? 'Sign in' : 'Create owner account'}
          </button>
        </form>

        <p className="mt-5 flex items-start gap-2 text-xs text-slate-500">
          <KeyRound size={14} className="mt-0.5 shrink-0" />
          {mode === 'signin'
            ? 'Admins see the dashboard. Rental-unit accounts (e.g. unit01@loyxky.app) open Browser Unit Mode.'
            : 'Only the very first account becomes the owner. The default master unlock PIN is 1234 — change it in Settings.'}
        </p>
      </motion.div>
    </div>
  );
}
