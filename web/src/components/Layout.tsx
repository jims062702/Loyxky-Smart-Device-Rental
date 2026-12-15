import { NavLink, Outlet } from 'react-router-dom';
import { signOut } from 'firebase/auth';
import { BarChart3, LayoutGrid, LogOut, Settings, Smartphone, Users } from 'lucide-react';
import { auth } from '../lib/firebase';
import { needsAttention } from '../lib/live';
import { useAdminData } from '../hooks/useAdminData';
import { useNow, useOnline } from '../hooks/useNow';
import { LiveDot } from './ui';
import Logo from './Logo';

const NAV = [
  { to: '/', label: 'Dashboard', icon: LayoutGrid, end: true },
  { to: '/renters', label: 'Renters', icon: Users },
  { to: '/devices', label: 'Devices', icon: Smartphone },
  { to: '/analytics', label: 'Analytics', icon: BarChart3 },
  { to: '/settings', label: 'Settings', icon: Settings },
];

export default function Layout() {
  const online = useOnline();
  const now = useNow(5000);
  const { devices } = useAdminData();
  const email = auth.currentUser?.email ?? '';
  const attention = devices.filter((d) => needsAttention(d, now)).length;

  return (
    <div className="min-h-screen md:pl-64">
      {/* Desktop sidebar */}
      <aside className="fixed inset-y-0 left-0 hidden w-64 flex-col border-r border-white/[0.06] bg-[#0b0b0d]/80 px-3 pb-3 pt-5 backdrop-blur-xl md:flex">
        <Brand />
        <div className="eyebrow mt-9 px-3">Menu</div>
        <nav className="mt-2.5 flex flex-col gap-1">
          {NAV.map(({ to, label, icon: Icon, end }) => (
            <NavLink
              key={to}
              to={to}
              end={end}
              className={({ isActive }) =>
                `group relative flex h-9 items-center gap-3 rounded-[10px] px-3 text-[13.5px] font-medium transition-colors ${
                  isActive
                    ? 'bg-white/[0.06] text-white shadow-[inset_0_1px_0_rgba(255,255,255,0.05)] ring-1 ring-inset ring-white/[0.05]'
                    : 'text-zinc-400 hover:bg-white/[0.03] hover:text-zinc-100'
                }`
              }
            >
              {({ isActive }) => (
                <>
                  {isActive && <span className="absolute -left-3 top-1/2 h-5 w-[3px] -translate-y-1/2 rounded-r-full bg-brand-400" />}
                  <Icon
                    size={17}
                    strokeWidth={1.8}
                    className={isActive ? 'text-brand-300' : 'text-zinc-500 transition-colors group-hover:text-zinc-300'}
                  />
                  <span className="flex-1">{label}</span>
                  {to === '/' && attention > 0 && (
                    <span className="tabular grid h-5 min-w-5 place-items-center rounded-full bg-red-500 px-1.5 text-[11px] font-semibold text-white">
                      {attention}
                    </span>
                  )}
                </>
              )}
            </NavLink>
          ))}
        </nav>

        <div className="mt-auto space-y-2">
          <Connection online={online} />
          <div className="flex items-center gap-3 rounded-xl px-2 py-2">
            <Avatar email={email} />
            <div className="min-w-0 flex-1">
              <div className="truncate text-[13px] font-medium text-zinc-100" title={email}>
                {email.split('@')[0] || 'Admin'}
              </div>
              <div className="truncate text-xs text-zinc-500">Admin</div>
            </div>
            <button className="btn-quiet h-8 w-8 px-0" onClick={() => signOut(auth)} aria-label="Sign out" title="Sign out">
              <LogOut size={15} />
            </button>
          </div>
        </div>
      </aside>

      {/* Mobile header */}
      <header className="sticky top-0 z-30 flex h-14 items-center justify-between border-b border-white/[0.06] bg-ink-950/75 px-4 backdrop-blur-xl md:hidden">
        <Brand compact />
        <div className="flex items-center gap-2">
          <span className="flex items-center gap-1.5 text-xs text-zinc-400">
            <LiveDot className={online ? 'bg-emerald-400' : 'bg-amber-400'} live={online} />
            {online ? 'Online' : 'Offline'}
          </span>
          <button className="btn-quiet h-8 w-8 px-0" onClick={() => signOut(auth)} aria-label="Sign out">
            <LogOut size={16} />
          </button>
        </div>
      </header>

      <main className="mx-auto max-w-[1180px] px-4 pb-28 pt-6 sm:px-6 md:px-10 md:pb-16 md:pt-10">
        <Outlet />
      </main>

      {/* Mobile bottom nav */}
      <nav className="fixed inset-x-3 bottom-3 z-30 grid grid-cols-5 rounded-2xl border border-white/[0.08] bg-zinc-900/80 p-1 pb-[max(0.25rem,env(safe-area-inset-bottom))] shadow-2xl shadow-black/60 backdrop-blur-xl md:hidden">
        {NAV.map(({ to, label, icon: Icon, end }) => (
          <NavLink
            key={to}
            to={to}
            end={end}
            className={({ isActive }) =>
              `relative flex flex-col items-center gap-1 rounded-xl py-2 text-[10px] font-medium transition-colors ${
                isActive ? 'bg-white/[0.07] text-white' : 'text-zinc-500'
              }`
            }
          >
            {({ isActive }) => (
              <>
                <Icon size={18} strokeWidth={1.8} className={isActive ? 'text-brand-300' : ''} />
                {label}
                {to === '/' && attention > 0 && <span className="absolute right-[calc(50%-16px)] top-1.5 h-2 w-2 rounded-full bg-red-500" />}
              </>
            )}
          </NavLink>
        ))}
      </nav>
    </div>
  );
}

function Brand({ compact = false }: { compact?: boolean }) {
  return (
    <div className="flex items-center gap-3 px-2">
      <Logo className="h-10 w-10" />
      <div className="leading-tight">
        <div className="text-[15px] font-semibold tracking-[-0.01em] text-white">LOYXKY</div>
        {!compact && <div className="text-[11px] text-zinc-500">Smart Device Rental</div>}
      </div>
    </div>
  );
}

function Avatar({ email }: { email: string }) {
  const letter = (email.trim()[0] ?? 'A').toUpperCase();
  return (
    <div className="grid h-8 w-8 shrink-0 place-items-center rounded-full bg-gradient-to-br from-brand-300 to-sky-500 text-[13px] font-semibold text-zinc-950 ring-2 ring-white/10">
      {letter}
    </div>
  );
}

function Connection({ online }: { online: boolean }) {
  return (
    <div className="well flex items-center gap-3 px-3 py-2.5">
      <LiveDot className={online ? 'bg-emerald-400' : 'bg-amber-400'} live={online} />
      <div className="min-w-0 leading-tight">
        <div className="text-[13px] font-medium text-zinc-200">{online ? 'Online' : 'Offline'}</div>
        <div className="truncate text-[11px] text-zinc-500">
          {online ? 'Changes sync instantly' : 'Saved here, syncs when back'}
        </div>
      </div>
    </div>
  );
}
