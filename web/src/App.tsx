import { useCallback, useState } from 'react';
import { BrowserRouter, Navigate, Route, Routes } from 'react-router-dom';
import { AnimatePresence } from 'framer-motion';
import { signOut } from 'firebase/auth';
import { ShieldX } from 'lucide-react';
import Splash from './components/Splash';
import Layout from './components/Layout';
import Logo from './components/Logo';
import { ErrorBoundary, ToastProvider } from './components/ui';
import { DeviceActionsProvider } from './components/DeviceActions';
import { AdminDataProvider } from './hooks/useAdminData';
import { useAuthRole } from './hooks/useAuthRole';
import { auth } from './lib/firebase';
import Login from './pages/Login';
import Dashboard from './pages/Dashboard';
import Renters from './pages/Renters';
import Devices from './pages/Devices';
import Analytics from './pages/Analytics';
import Settings from './pages/Settings';
import UnitScreen from './pages/UnitScreen';

export default function App() {
  const [splash, setSplash] = useState(true);
  const done = useCallback(() => setSplash(false), []);
  const { user, role, loading, refresh } = useAuthRole();

  return (
    <ToastProvider>
      <AnimatePresence>{splash && <Splash key="splash" onDone={done} />}</AnimatePresence>
      {!splash && (
        <ErrorBoundary>
          <Shell user={user} role={role} loading={loading} refresh={refresh} />
        </ErrorBoundary>
      )}
    </ToastProvider>
  );
}

function Shell({ user, role, loading, refresh }: ReturnType<typeof useAuthRole>) {
  if (loading) {
    return (
      <div className="flex min-h-screen items-center justify-center">
        <Logo className="h-14 w-14 animate-pulse" glow />
      </div>
    );
  }
  if (!user) return <Login onSignedIn={refresh} />;
  if (role === 'device') return <UnitScreen user={user} />;
  if (role !== 'admin') {
    return (
      <div className="flex min-h-screen items-center justify-center p-6">
        <div className="w-full max-w-sm">
          <ShieldX size={20} className="text-red-400" />
          <h1 className="mt-3 text-base font-semibold">No access</h1>
          <p className="mt-1 text-sm text-zinc-500">
            {user.email} isn't an admin or a rental unit account for this shop.
          </p>
          <button className="btn-ghost mt-4" onClick={() => signOut(auth)}>Sign out</button>
        </div>
      </div>
    );
  }
  return (
    // The router must wrap the action modals: they contain <Link>s.
    // Opt in to the React Router v7 behaviour now (silences its two "future flag" warnings).
    // No route here uses a relative link inside a splat route, so nothing else changes.
    <BrowserRouter future={{ v7_startTransition: true, v7_relativeSplatPath: true }}>
      <AdminDataProvider>
        <DeviceActionsProvider>
          <Routes>
            <Route element={<Layout />}>
              <Route index element={<Dashboard />} />
              <Route path="renters" element={<Renters />} />
              <Route path="devices" element={<Devices />} />
              <Route path="analytics" element={<Analytics />} />
              <Route path="settings" element={<Settings />} />
              <Route path="*" element={<Navigate to="/" replace />} />
            </Route>
          </Routes>
        </DeviceActionsProvider>
      </AdminDataProvider>
    </BrowserRouter>
  );
}
