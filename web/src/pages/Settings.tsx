import { useState } from 'react';
import { Check, Eye, EyeOff, KeyRound, Monitor, Smartphone, Volume2, X } from 'lucide-react';
import { useAdminData } from '../hooks/useAdminData';
import { saveMasterPin } from '../lib/actions';
import { isValidPin } from '../lib/pin';
import { formatPeso, priceFor, RATE_PER_HOUR } from '../lib/pricing';
import { webAlarm } from '../lib/alarm';
import { auth } from '../lib/firebase';
import { useToast } from '../components/ui';

const CAPABILITIES: { feature: string; android: string; web: string; webOk: boolean | 'partial' }[] = [
  { feature: 'Local countdown (offline)', android: 'Native foreground service, elapsedRealtime()', web: 'performance.now() while the tab is open', webOk: 'partial' },
  { feature: 'Sticky live notification', android: 'Ongoing, re-spawned if dismissed', web: 'Tab title only', webOk: false },
  { feature: '10m / 5m reminders', android: 'Notification + chime / vibration', web: 'On-screen + chime (+ vibration on Android Chrome)', webOk: 'partial' },
  { feature: 'Auto-lock at 00:00', android: 'Kiosk Lock Task (Home/Recents blocked)', web: 'Full-screen overlay; user can leave the browser', webOk: 'partial' },
  { feature: '"Bayad!" alarm', android: 'STREAM_ALARM forced to 100%, volume keys blocked', web: 'Plays at page volume; cannot force system volume', webOk: 'partial' },
  { feature: 'Anti force-stop / clear-data / uninstall', android: 'Device Owner policies', web: 'Not possible in a browser', webOk: false },
  { feature: 'Boot persistence', android: 'BOOT_COMPLETED receiver restores the lock', web: 'Restores on next page open', webOk: 'partial' },
  { feature: 'Safe-mode / factory-reset / clock blocks', android: 'DISALLOW_SAFE_BOOT / FACTORY_RESET / CONFIG_DATE_TIME', web: 'Not possible', webOk: false },
  { feature: 'Owner PIN unlock offline', android: 'Salted hash cached on phone + biometrics', web: 'Salted hash cached in browser', webOk: true },
];

export default function Settings() {
  const { settings } = useAdminData();
  const { run } = useToast();
  const [show, setShow] = useState(false);
  const [pin, setPin] = useState('');
  const [pin2, setPin2] = useState('');

  const canSave = isValidPin(pin) && pin === pin2;

  return (
    <div className="space-y-6">
      <h1 className="text-2xl font-black tracking-tight">Settings</h1>

      {/* Visible master unlock PIN */}
      <section className="card p-5">
        <h2 className="flex items-center gap-2 font-bold"><KeyRound size={18} /> Master Device Unlock PIN</h2>
        <p className="mt-1 text-sm text-slate-400">
          Unlocks any locked or paused rental phone on the phone itself, even offline. Only admins can see it here;
          phones store a salted hash.
        </p>
        <div className="mt-4 flex items-center gap-3">
          <div className="tabular rounded-2xl border border-white/10 bg-ink-900 px-5 py-3 font-mono text-3xl font-black tracking-[0.4em]">
            {settings?.masterPin ? (show ? settings.masterPin : '•'.repeat(settings.masterPin.length)) : '— —'}
          </div>
          <button className="btn-ghost" onClick={() => setShow((s) => !s)} aria-label={show ? 'Hide PIN' : 'Show PIN'}>
            {show ? <EyeOff size={18} /> : <Eye size={18} />} {show ? 'Hide' : 'Show'}
          </button>
        </div>
        <div className="mt-5 grid gap-3 sm:grid-cols-[1fr,1fr,auto]">
          <input className="input font-mono" inputMode="numeric" maxLength={8} placeholder="New PIN (4–8 digits)" value={pin} onChange={(e) => setPin(e.target.value.replace(/\D/g, ''))} />
          <input className="input font-mono" inputMode="numeric" maxLength={8} placeholder="Repeat new PIN" value={pin2} onChange={(e) => setPin2(e.target.value.replace(/\D/g, ''))} />
          <button
            className="btn-primary"
            disabled={!canSave}
            onClick={async () => {
              if (await run('Master PIN updated — phones pick it up on next sync', () => saveMasterPin(pin))) {
                setPin('');
                setPin2('');
                setShow(true);
              }
            }}
          >
            Save PIN
          </button>
        </div>
        {pin2 && pin !== pin2 && <p className="mt-2 text-xs text-red-300">PINs do not match.</p>}
      </section>

      {/* Rate */}
      <section className="card p-5">
        <h2 className="font-bold">Rate</h2>
        <p className="mt-1 text-sm text-slate-400">
          Fixed at <b className="text-brand-300">₱{RATE_PER_HOUR}.00 = 1 hour</b>, pro-rated per minute. Test Unit - 1 Min is always ₱0.00.
        </p>
        <div className="mt-3 flex flex-wrap gap-2 text-sm">
          {[1800, 2700, 3600, 5400, 3 * 3600, 5 * 3600].map((s) => (
            <span key={s} className="rounded-lg bg-ink-900 px-3 py-1.5">
              {s >= 3600 ? `${s / 3600}h` : `${s / 60}m`} → <b>{formatPeso(priceFor(s))}</b>
            </span>
          ))}
        </div>
      </section>

      {/* Alarm preview */}
      <section className="card p-5">
        <h2 className="flex items-center gap-2 font-bold"><Volume2 size={18} /> Alarm preview</h2>
        <p className="mt-1 text-sm text-slate-400">
          Plays the bundled <code>bayad-bisaya.mp3</code> in this browser for 5 s. To test the real phone path (max volume),
          use the speaker button on an Available unit.
        </p>
        <button className="btn-warn mt-3" onClick={() => webAlarm.test(5000)}>
          <Volume2 size={16} /> Test Alarm here
        </button>
      </section>

      {/* Capabilities */}
      <section className="card overflow-hidden">
        <div className="p-5 pb-3">
          <h2 className="font-bold">Web vs. Android native lock capabilities</h2>
          <p className="mt-1 text-sm text-slate-400">
            Hard enforcement only exists in the Android app with Device Owner. Browser Unit Mode (any phone signed in to this
            website with a unit account) is a soft lock, so use it for trusted renters or iPhones.
          </p>
        </div>
        <div className="overflow-x-auto">
          <table className="w-full min-w-[640px] text-left text-sm">
            <thead className="border-y border-white/5 bg-ink-900/60 text-xs uppercase tracking-wide text-slate-400">
              <tr>
                <th className="px-5 py-2.5">Protection</th>
                <th className="px-5 py-2.5"><span className="flex items-center gap-1"><Smartphone size={13} /> Android app</span></th>
                <th className="px-5 py-2.5"><span className="flex items-center gap-1"><Monitor size={13} /> Web (Vercel)</span></th>
              </tr>
            </thead>
            <tbody>
              {CAPABILITIES.map((c) => (
                <tr key={c.feature} className="border-b border-white/5 last:border-0">
                  <td className="px-5 py-2.5 font-medium">{c.feature}</td>
                  <td className="px-5 py-2.5 text-slate-300"><span className="mr-1 text-emerald-400">✓</span>{c.android}</td>
                  <td className="px-5 py-2.5 text-slate-400">
                    {c.webOk === true ? <Check size={13} className="mr-1 inline text-emerald-400" /> : c.webOk === 'partial' ? <span className="mr-1 text-amber-400">~</span> : <X size={13} className="mr-1 inline text-red-400" />}
                    {c.web}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </section>

      {/* Device owner cheat sheet */}
      <section className="card p-5">
        <h2 className="font-bold">Device Owner setup (once per phone, via ADB)</h2>
        <ol className="mt-2 list-decimal space-y-1 pl-5 text-sm text-slate-400">
          <li>Factory-reset the phone, skip adding any Google account, then enable USB debugging.</li>
          <li>Install the LOYXKY APK, then run:</li>
        </ol>
        <pre className="mt-3 overflow-x-auto rounded-xl bg-ink-950 p-4 font-mono text-xs text-brand-300">
{`adb install loyxky-rental.apk
adb shell dpm set-device-owner app.loyxky.rental/.LoyxkyDeviceAdminReceiver`}
        </pre>
        <p className="mt-2 text-xs text-slate-500">Full guide: docs/DEVICE_OWNER_SETUP.md in the repository.</p>
      </section>

      <section className="card p-5 text-sm text-slate-400">
        Signed in as <b className="text-slate-200">{auth.currentUser?.email}</b>
      </section>
    </div>
  );
}
