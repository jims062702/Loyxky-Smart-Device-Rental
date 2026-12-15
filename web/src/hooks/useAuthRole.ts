import { useEffect, useState } from 'react';
import { onAuthStateChanged, type User } from 'firebase/auth';
import { doc, getDoc } from 'firebase/firestore';
import { auth, db } from '../lib/firebase';

export type Role = 'admin' | 'device' | 'none';

export interface AuthState {
  user: User | null;
  role: Role | null; // null while resolving
  loading: boolean;
}

const roleKey = (uid: string) => `loyxky.role.${uid}`;

/** Resolves who is signed in: an Admin/Owner, a rental Device account, or neither. */
async function resolveRole(user: User): Promise<Role> {
  try {
    if ((await getDoc(doc(db, 'admins', user.uid))).exists()) return 'admin';
  } catch {
    /* offline without cache, fall through */
  }
  try {
    if ((await getDoc(doc(db, 'devices', user.uid))).exists()) return 'device';
  } catch {
    /* permission-denied for non-device accounts */
  }
  // Offline fallback: last known role on this browser.
  const cached = localStorage.getItem(roleKey(user.uid)) as Role | null;
  return cached ?? 'none';
}

export function useAuthRole(): AuthState & { refresh: () => void } {
  const [state, setState] = useState<AuthState>({ user: null, role: null, loading: true });
  const [nonce, setNonce] = useState(0);

  useEffect(() => {
    return onAuthStateChanged(auth, async (user) => {
      if (!user) {
        setState({ user: null, role: null, loading: false });
        return;
      }
      setState({ user, role: null, loading: true });
      const role = await resolveRole(user);
      if (role !== 'none') localStorage.setItem(roleKey(user.uid), role);
      setState({ user, role, loading: false });
    });
  }, [nonce]);

  return { ...state, refresh: () => setNonce((n) => n + 1) };
}
