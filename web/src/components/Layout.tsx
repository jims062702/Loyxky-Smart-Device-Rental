import { NavLink, Outlet } from 'react-router-dom';
import { signOut } from 'firebase/auth';
import { BarChart3, LayoutDashboard, LogOut, Settings, Smartphone, Users, Wifi, WifiOff } from 'lucide-react';
import { auth } from '../lib/firebase';
import { useOnline } from '../hooks/useNow';

const NAV = [
  { to: '/', label: 'Dashboard', icon: LayoutDashboard, end: true },
  { to: '/renters', label: 'Renters', icon: Users },
  { to: '/devices', label: 'Devices', icon: Smartphone },
  { to: '/analytics', label: 'Analytics', icon: BarChart3 },
  { to: '/settings', label: 'Settings', icon: Settings },
];

export default function Layout() {
  const online = useOnline();
  return (
    <div className="min-h-screen md:pl-60">
      {/* Desktop sidebar */}
      <aside className="fixed inset-y-0 left-0 hidden w-60 flex-col border-r border-white/5 bg-ink-900/70 p-4 backdrop-blur md:flex">
        <Brand />
        <nav className="mt-8 flex flex-col gap-1">
          {NAV.map(({ to, label, icon: Icon, end }) => (
            <NavLink
              key={to}
              to={to}
              end={end}
              className={({ isActive }) =>
                `flex items-center gap-3 rounded-xl px-3 py-2.5 text-sm font-medium transition ${
                  isActive ? 'bg-brand-400/15 text-brand-300' : 'text-slate-400 hover:bg-white/5 hover:text-slate-100'
                }`
              }
            >
              <Icon size={18} /> {label}
            </NavLink>
          ))}
        </nav>
        <div className="mt-auto space-y-3">
          <OnlinePill online={online} />
          <button className="btn-ghost w-full" onClick={() => signOut(auth)}>
            <LogOut size={16} /> Sign out
          </button>
        </div>
      </aside>

      {/* Mobile header */}
      <header className="sticky top-0 z-30 flex items-center justify-between border-b border-white/5 bg-ink-950/85 px-4 py-3 backdrop-blur md:hidden">
        <Brand compact />
        <div className="flex items-center gap-2">
          <OnlinePill online={online} />
          <button className="rounded-lg p-2 text-slate-400 hover:bg-white/10" onClick={() => signOut(auth)} aria-label="Sign out">
            <LogOut size={18} />
          </button>
        </div>
      </header>

      <main className="mx-auto max-w-7xl px-4 pb-28 pt-5 sm:px-6 md:pb-10 md:pt-8">
        <Outlet />
      </main>

      {/* Mobile bottom nav */}
      <nav className="fixed inset-x-0 bottom-0 z-30 grid grid-cols-5 border-t border-white/5 bg-ink-900/95 pb-[env(safe-area-inset-bottom)] backdrop-blur md:hidden">
        {NAV.map(({ to, label, icon: Icon, end }) => (
          <NavLink
            key={to}
            to={to}
            end={end}
            className={({ isActive }) =>
              `flex flex-col items-center gap-0.5 py-2.5 text-[10px] font-medium ${isActive ? 'text-brand-300' : 'text-slate-500'}`
            }
          >
            <Icon size={20} />
            {label}
          </NavLink>
        ))}
      </nav>
    </div>
  );
}

function Brand({ compact = false }: { compact?: boolean }) {
  return (
    <div className="flex items-center gap-2.5">
      <img src="/logo.svg" alt="" className={compact ? 'h-8 w-8' : 'h-10 w-10'} />
      <div className="leading-tight">
        <div className="text-lg font-black tracking-tight">LOYXKY</div>
        <div className="text-[9px] font-semibold tracking-[0.25em] text-slate-500">SMART DEVICE RENTAL</div>
      </div>
    </div>
  );
}

function OnlinePill({ online }: { online: boolean }) {
  return (
    <span
      className={`inline-flex items-center gap-1.5 rounded-full px-2.5 py-1 text-[11px] font-semibold ${
        online ? 'bg-emerald-400/10 text-emerald-300' : 'bg-amber-400/15 text-amber-300'
      }`}
      title={online ? 'Online — changes sync instantly' : 'Offline — changes are queued and sync automatically'}
    >
      {online ? <Wifi size={12} /> : <WifiOff size={12} />}
      {online ? 'Online' : 'Offline'}
    </span>
  );
}
