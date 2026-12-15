import { useCallback, useState } from 'react';
import { BrowserRouter, Navigate, Route, Routes } from 'react-router-dom';
import { AnimatePresence } from 'framer-motion';
import { signOut } from 'firebase/auth';
import { ShieldX } from 'lucide-react';
import Splash from './components/Splash';
import Layout from './components/Layout';
import { ToastProvider } from './components/ui';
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
      {!splash && <Shell user={user} role={role} loading={loading} refresh={refresh} />}
    </ToastProvider>
  );
}

function Shell({ user, role, loading, refresh }: ReturnType<typeof useAuthRole>) {
  if (loading) {
    return (
      <div className="flex min-h-screen items-center justify-center">
        <img src="/logo.svg" alt="Loading" className="h-14 w-14 animate-pulse" />
      </div>
    );
  }
  if (!user) return <Login onSignedIn={refresh} />;
  if (role === 'device') return <UnitScreen user={user} />;
  if (role !== 'admin') {
    return (
      <div className="flex min-h-screen flex-col items-center justify-center gap-4 p-6 text-center">
        <ShieldX size={48} className="text-red-400" />
        <h1 className="text-xl font-bold">This account has no LOYXKY access</h1>
        <p className="max-w-sm text-sm text-slate-400">
          {user.email} is neither the owner/admin nor a provisioned rental unit.
        </p>
        <button className="btn-ghost" onClick={() => signOut(auth)}>Sign out</button>
      </div>
    );
  }
  return (
    <AdminDataProvider>
      <DeviceActionsProvider>
        <BrowserRouter>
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
        </BrowserRouter>
      </DeviceActionsProvider>
    </AdminDataProvider>
  );
}
