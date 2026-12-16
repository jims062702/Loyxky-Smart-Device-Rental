import { useState, type FormEvent, type ReactNode } from 'react';
import { signOut } from 'firebase/auth';
import { ChevronDown, Eye, EyeOff, LockKeyhole, ShieldCheck, Store, UserRound, Volume2 } from 'lucide-react';
import { useAdminData } from '../hooks/useAdminData';
import { saveMasterPin, saveProtectionPassword } from '../lib/actions';
import { isValidPin, isValidProtectionPassword } from '../lib/pin';
import { formatPeso, priceFor, RATE_PER_HOUR } from '../lib/pricing';
import { webAlarm } from '../lib/alarm';
import { auth } from '../lib/firebase';
import { accountErrorText, changeEmail, changePassword, isValidEmail } from '../lib/account';
import { Modal, ModalActions, PageHeader, PasswordInput, useToast } from '../components/ui';

const CAPABILITIES: { feature: string; android: string; web: string; webOk: boolean | 'partial' }[] = [
  { feature: 'Local countdown (offline)', android: 'Native foreground service, elapsedRealtime()', web: 'performance.now() while the tab is open', webOk: 'partial' },
  { feature: 'Sticky live notification', android: 'Ongoing, re-spawned if dismissed', web: 'Tab title only', webOk: false },
  { feature: '10m / 5m reminders', android: 'Notification + chime / vibration', web: 'On-screen + chime (+ vibration on Android Chrome)', webOk: 'partial' },
  { feature: 'Auto-lock at 00:00', android: 'Kiosk Lock Task (Home/Recents blocked)', web: 'Full-screen overlay; user can leave the browser', webOk: 'partial' },
  { feature: '"Bayad!" alarm', android: 'STREAM_ALARM forced to 100%, volume keys blocked', web: 'Plays at page volume; cannot force system volume', webOk: 'partial' },
  { feature: 'Anti force-stop / clear data / clear cache / uninstall', android: 'Device Owner policies; lifted only with the protection password', web: 'Not possible in a browser', webOk: false },
  { feature: 'Boot persistence', android: 'BOOT_COMPLETED receiver restores the lock', web: 'Restores on next page open', webOk: 'partial' },
  { feature: 'Safe-mode / factory-reset / clock blocks', android: 'DISALLOW_SAFE_BOOT / FACTORY_RESET / CONFIG_DATE_TIME', web: 'Not possible', webOk: false },
  { feature: 'Owner PIN unlock offline', android: 'Phone keeps a protected copy of its PINs', web: 'Browser keeps a protected copy', webOk: true },
];

export default function Settings() {
  const { settings } = useAdminData();
  const { run } = useToast();
  const [show, setShow] = useState(false);
  const [pin, setPin] = useState('');
  const [pin2, setPin2] = useState('');

  const canSave = isValidPin(pin) && pin === pin2;
  const master = settings?.masterPin;
  const protection = settings?.protectionPassword;
  const [showProt, setShowProt] = useState(false);
  const [prot, setProt] = useState('');
  const [prot2, setProt2] = useState('');
  const canSaveProt = isValidProtectionPassword(prot) && prot === prot2;
  const [account, setAccount] = useState<'email' | 'password' | null>(null);

  return (
    <div className="space-y-6">
      <PageHeader title="Settings" sub="Security, pricing and your account." />

      <Section icon={<LockKeyhole size={16} />} title="Security" sub="The PINs and password that control your rental phones.">
        <Row title="Master unlock PIN" description="Unlocks every rental phone, even offline. Use it when a phone's own PINs aren't available.">
          <div className="flex items-center gap-2">
            <span className="tabular flex min-w-[6rem] items-center justify-center rounded-[10px] bg-black/30 px-3 py-2 font-mono text-base tracking-[0.3em] ring-1 ring-inset ring-white/[0.08]">
              {master ? (show ? master : '•'.repeat(master.length)) : '—'}
            </span>
            <button className="btn-icon" onClick={() => setShow((s) => !s)} aria-label={show ? 'Hide PIN' : 'Show PIN'}>
              {show ? <EyeOff size={15} /> : <Eye size={15} />}
            </button>
          </div>
        </Row>

        <Row title="Change master PIN" description="4 to 8 digits. Phones get the new PIN the next time they're online.">
          <div className="flex flex-wrap items-center gap-2">
            <input className="input w-36 font-mono" name="masterPin" aria-label="New master PIN" inputMode="numeric" maxLength={8} placeholder="New PIN" value={pin} onChange={(e) => setPin(e.target.value.replace(/\D/g, ''))} />
            <input className="input w-36 font-mono" name="masterPinRepeat" aria-label="Repeat master PIN" inputMode="numeric" maxLength={8} placeholder="Repeat" value={pin2} onChange={(e) => setPin2(e.target.value.replace(/\D/g, ''))} />
            <button
              className="btn-primary"
              disabled={!canSave}
              onClick={async () => {
                if (await run('Master PIN changed', () => saveMasterPin(pin))) {
                  setPin('');
                  setPin2('');
                  setShow(true);
                }
              }}
            >
              Save
            </button>
            {pin2 && pin !== pin2 && <p className="w-full text-xs text-red-400">The PINs don't match.</p>}
          </div>
        </Row>

        <Row
          title="Protection password"
          description="Renters can't uninstall LOYXKY or factory reset a rental phone. To do either, open LOYXKY on the phone, go to Owner → Remove protection, and enter this password. Owner PINs can't do it."
        >
          <div className="space-y-2">
            <div className="flex items-center gap-2">
              {protection ? (
                <span className="flex min-w-[9rem] items-center gap-2 rounded-[10px] bg-black/30 px-3 py-2 font-mono text-sm ring-1 ring-inset ring-white/[0.08]">
                  <ShieldCheck size={14} className="shrink-0 text-emerald-400" />
                  {showProt ? protection : '•'.repeat(10)}
                </span>
              ) : (
                <span className="text-[13px] text-amber-300">Not set yet: the master PIN works until you set one.</span>
              )}
              {protection && (
                <button className="btn-icon" onClick={() => setShowProt((v) => !v)} aria-label={showProt ? 'Hide password' : 'Show password'}>
                  {showProt ? <EyeOff size={15} /> : <Eye size={15} />}
                </button>
              )}
            </div>
            <div className="flex flex-wrap items-center gap-2">
              <PasswordInput wrapperClassName="relative w-44" name="protectionPassword" aria-label="New protection password" autoComplete="new-password" placeholder={protection ? 'New password' : 'Password (6+)'} value={prot} onChange={(e) => setProt(e.target.value)} />
              <PasswordInput wrapperClassName="relative w-44" name="protectionPasswordRepeat" aria-label="Repeat protection password" autoComplete="new-password" placeholder="Repeat" value={prot2} onChange={(e) => setProt2(e.target.value)} />
              <button
                className="btn-primary"
                disabled={!canSaveProt}
                onClick={async () => {
                  if (await run('Protection password saved. Phones get it the next time they are online', () => saveProtectionPassword(prot))) {
                    setProt('');
                    setProt2('');
                  }
                }}
              >
                Save
              </button>
            </div>
            {prot2 && prot !== prot2 && <p className="text-xs text-red-400">The passwords don't match.</p>}
            {prot && prot.length < 6 && <p className="text-xs text-zinc-500">Use at least 6 characters.</p>}
          </div>
        </Row>

      </Section>

      <Section icon={<Store size={16} />} title="Shop" sub="Pricing and the alarm sound.">
        <Row title="Rate" description="Charged per minute. The 1-minute test is always free.">
          <div className="text-sm">
            <span className="font-medium">{formatPeso(RATE_PER_HOUR)}</span> <span className="text-zinc-500">per hour</span>
            <div className="tabular mt-1 text-xs text-zinc-500">
              {[1800, 5400, 3 * 3600].map((sec) => `${sec >= 3600 ? `${sec / 3600}h` : `${sec / 60}m`} = ${formatPeso(priceFor(sec))}`).join(' · ')}
            </div>
          </div>
        </Row>

        <Row title="Alarm sound" description="Plays the alarm in this browser for 5 seconds. To ring a phone, use its speaker button on the dashboard.">
          <button className="btn-ghost" onClick={() => webAlarm.test(5000)}>
            <Volume2 size={15} /> Play
          </button>
        </Row>

      </Section>

      <Section
        icon={<UserRound size={16} />}
        title="Account"
        sub="Handing the shop to a new owner? Change the email and password here, then the master PIN and protection password above."
      >
        <Row title="Email" description={auth.currentUser?.email ?? ''}>
          <button className="btn-ghost" onClick={() => setAccount('email')}>
            Change email
          </button>
        </Row>
        <Row title="Password" description="The password you sign in with.">
          <button className="btn-ghost" onClick={() => setAccount('password')}>
            Change password
          </button>
        </Row>
        <Row title="Sign out" description="You can sign in again with the same email and password.">
          <button className="btn-ghost" onClick={() => signOut(auth)}>
            Sign out
          </button>
        </Row>
      </Section>
      <ChangeEmailModal open={account === 'email'} onClose={() => setAccount(null)} />
      <ChangePasswordModal open={account === 'password'} onClose={() => setAccount(null)} />

      <details className="card group">
        <summary className="flex cursor-pointer select-none items-center justify-between px-4 py-3 text-sm font-medium text-zinc-300 hover:text-zinc-100">
          Advanced: what the Android app can do that a browser can't
          <ChevronDown size={15} className="text-zinc-500 transition-transform group-open:rotate-180" />
        </summary>
        <div className="overflow-x-auto border-t border-white/[0.06]">
          <table className="w-full min-w-[620px] text-left text-[13px]">
            <thead className="text-xs text-zinc-500">
              <tr>
                <th className="px-4 py-2 font-normal">Protection</th>
                <th className="px-4 py-2 font-normal">Android app</th>
                <th className="px-4 py-2 font-normal">Browser</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-white/[0.06]">
              {CAPABILITIES.map((c) => (
                <tr key={c.feature}>
                  <td className="px-4 py-2 text-zinc-200">{c.feature}</td>
                  <td className="px-4 py-2 text-zinc-400">{c.android}</td>
                  <td className="px-4 py-2 text-zinc-500">
                    <span className={`mr-1.5 ${c.webOk === true ? 'text-emerald-400' : c.webOk === 'partial' ? 'text-amber-400' : 'text-red-400'}`}>
                      {c.webOk === true ? 'Yes' : c.webOk === 'partial' ? 'Partly' : 'No'}
                    </span>
                    {c.web}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
        <div className="border-t border-white/[0.06] px-4 py-3 text-[13px] text-zinc-400">
          <p>
            Each rental phone needs a one-time setup with a computer (see <code className="text-zinc-300">docs/DEVICE_OWNER_SETUP.md</code>):
          </p>
          <pre className="mt-2 overflow-x-auto rounded-md border border-white/[0.06] bg-ink-950 p-3 font-mono text-xs text-zinc-300">
{`adb install loyxky-rental.apk
adb shell dpm set-device-owner app.loyxky.rental/.LoyxkyDeviceAdminReceiver`}
          </pre>
        </div>
      </details>
    </div>
  );
}

function Section({ icon, title, sub, children }: { icon: ReactNode; title: string; sub?: string; children: ReactNode }) {
  return (
    <section className="card overflow-hidden">
      <div className="flex items-center gap-3 border-b border-white/[0.06] px-5 py-4">
        <div className="icon-tile h-9 w-9 text-brand-300">{icon}</div>
        <div className="min-w-0">
          <h2 className="section-title">{title}</h2>
          {sub && <p className="mt-0.5 text-[13px] text-zinc-500">{sub}</p>}
        </div>
      </div>
      <div className="divide-y divide-white/[0.06]">{children}</div>
    </section>
  );
}

function Row({ title, description, children }: { title: string; description?: string; children: ReactNode }) {
  return (
    <div className="flex flex-col gap-3 px-5 py-5 sm:flex-row sm:items-center sm:justify-between sm:gap-8">
      <div className="min-w-0 sm:max-w-md">
        <div className="text-sm font-medium">{title}</div>
        {description && <p className="mt-0.5 text-[13px] text-zinc-500">{description}</p>}
      </div>
      <div className="shrink-0">{children}</div>
    </div>
  );
}

function ChangeEmailModal({ open, onClose }: { open: boolean; onClose: () => void }) {
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [sentTo, setSentTo] = useState<string | null>(null);
  const current = auth.currentUser?.email ?? '';
  const valid = isValidEmail(email) && email.trim().toLowerCase() !== current.toLowerCase() && password.length > 0;

  const close = () => {
    onClose();
    // Clear after the closing animation, so the form doesn't flash empty while it fades out.
    window.setTimeout(() => {
      setEmail('');
      setPassword('');
      setError(null);
      setSentTo(null);
    }, 200);
  };

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    if (!valid || busy) return;
    setBusy(true);
    setError(null);
    try {
      await changeEmail(password, email);
      setSentTo(email.trim());
    } catch (err) {
      setError(accountErrorText(err));
    } finally {
      setBusy(false);
    }
  };

  if (sentTo) {
    return (
      <Modal open={open} onClose={close} title="Check the new inbox">
        <div className="space-y-3 text-sm leading-relaxed text-zinc-400 [&_b]:font-medium [&_b]:text-zinc-100">
          <p>
            We sent a confirmation link to <b>{sentTo}</b>. Open it to finish the change.
          </p>
          <p>
            Until then, keep signing in with <b>{current}</b>. After the change you'll be signed out; sign in again with the new
            email. Your shop and admin access stay the same.
          </p>
          <p className="text-[13px] text-zinc-500">No email after a few minutes? Check spam, or try again.</p>
        </div>
        <ModalActions>
          <button className="btn-primary" onClick={close}>
            Done
          </button>
        </ModalActions>
      </Modal>
    );
  }

  return (
    <Modal
      open={open}
      onClose={close}
      title="Change email"
      description={
        <>
          You sign in with <span className="text-zinc-200">{current}</span>.
        </>
      }
    >
      <form onSubmit={submit} className="space-y-4">
        <div>
          <label className="label" htmlFor="newEmail">
            New email
          </label>
          <input id="newEmail" className="input" type="email" autoComplete="email" autoFocus value={email} onChange={(e) => setEmail(e.target.value)} />
        </div>
        <div>
          <label className="label" htmlFor="emailCurrentPassword">
            Current password
          </label>
          <PasswordInput id="emailCurrentPassword" autoComplete="current-password" value={password} onChange={(e) => setPassword(e.target.value)} />
        </div>
        <p className="text-[13px] text-zinc-500">We email a confirmation link to the new address. The email changes only when that link is opened.</p>
        {error && <p className="text-[13px] text-red-400">{error}</p>}
        <ModalActions>
          <button type="button" className="btn-ghost" onClick={close}>
            Cancel
          </button>
          <button type="submit" className="btn-primary" disabled={!valid || busy}>
            {busy ? 'Sending…' : 'Send confirmation link'}
          </button>
        </ModalActions>
      </form>
    </Modal>
  );
}

function ChangePasswordModal({ open, onClose }: { open: boolean; onClose: () => void }) {
  const { push } = useToast();
  const [current, setCurrent] = useState('');
  const [next, setNext] = useState('');
  const [repeat, setRepeat] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const valid = current.length > 0 && next.length >= 6 && next === repeat;

  const close = () => {
    onClose();
    window.setTimeout(() => {
      setCurrent('');
      setNext('');
      setRepeat('');
      setError(null);
    }, 200);
  };

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    if (!valid || busy) return;
    setBusy(true);
    setError(null);
    try {
      await changePassword(current, next);
      close();
      push('success', 'Password changed. Other devices on this account must sign in again.');
    } catch (err) {
      setError(accountErrorText(err));
    } finally {
      setBusy(false);
    }
  };

  return (
    <Modal open={open} onClose={close} title="Change password" description={auth.currentUser?.email ?? ''}>
      <form onSubmit={submit} className="space-y-4">
        <input type="email" className="hidden" autoComplete="username" value={auth.currentUser?.email ?? ''} readOnly />
        <div>
          <label className="label" htmlFor="currentPassword">
            Current password
          </label>
          <PasswordInput id="currentPassword" autoComplete="current-password" autoFocus value={current} onChange={(e) => setCurrent(e.target.value)} />
        </div>
        <div>
          <label className="label" htmlFor="newPassword">
            New password
          </label>
          <PasswordInput id="newPassword" autoComplete="new-password" value={next} onChange={(e) => setNext(e.target.value)} />
          {next && next.length < 6 && <p className="mt-1.5 text-xs text-zinc-500">Use at least 6 characters.</p>}
        </div>
        <div>
          <label className="label" htmlFor="repeatPassword">
            Repeat new password
          </label>
          <PasswordInput id="repeatPassword" autoComplete="new-password" value={repeat} onChange={(e) => setRepeat(e.target.value)} />
          {repeat && next !== repeat && <p className="mt-1.5 text-xs text-red-400">The passwords don't match.</p>}
        </div>
        {error && <p className="text-[13px] text-red-400">{error}</p>}
        <ModalActions>
          <button type="button" className="btn-ghost" onClick={close}>
            Cancel
          </button>
          <button type="submit" className="btn-primary" disabled={!valid || busy}>
            {busy ? 'Saving…' : 'Change password'}
          </button>
        </ModalActions>
      </form>
    </Modal>
  );
}
