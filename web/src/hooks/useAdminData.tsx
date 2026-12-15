import { createContext, useContext, useMemo, type ReactNode } from 'react';
import { collection, doc, orderBy, query } from 'firebase/firestore';
import { db } from '../lib/firebase';
import type { Device, GlobalSettings, Renter } from '../lib/types';
import { useCollection, useDocument } from './useFirestore';

interface AdminData {
  devices: Device[];
  renters: Renter[];
  settings: GlobalSettings | null;
  loading: boolean;
  fromCache: boolean;
  renterById: Map<string, Renter>;
}

const Ctx = createContext<AdminData | null>(null);

/**
 * ONE listener per collection for the whole admin UI (Spark-plan friendly):
 * reads are only billed when a document actually changes.
 */
export function AdminDataProvider({ children }: { children: ReactNode }) {
  const devices = useCollection<Device>(query(collection(db, 'devices'), orderBy('label')), []);
  const renters = useCollection<Renter>(query(collection(db, 'renters'), orderBy('name')), []);
  const settings = useDocument<GlobalSettings>(doc(db, 'settings', 'global'), []);

  const value = useMemo<AdminData>(
    () => ({
      devices: devices.data,
      renters: renters.data,
      settings: settings.data,
      loading: devices.loading || renters.loading,
      fromCache: devices.fromCache,
      renterById: new Map(renters.data.map((r) => [r.id, r])),
    }),
    [devices, renters, settings],
  );
  return <Ctx.Provider value={value}>{children}</Ctx.Provider>;
}

export function useAdminData(): AdminData {
  const v = useContext(Ctx);
  if (!v) throw new Error('useAdminData outside AdminDataProvider');
  return v;
}

