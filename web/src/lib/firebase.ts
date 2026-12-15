import { initializeApp, getApp, getApps, deleteApp, type FirebaseApp } from 'firebase/app';
import {
  getAuth,
  initializeAuth,
  inMemoryPersistence,
  createUserWithEmailAndPassword,
  signInWithEmailAndPassword,
  signOut,
} from 'firebase/auth';
import {
  initializeFirestore,
  persistentLocalCache,
  persistentMultipleTabManager,
  type Firestore,
} from 'firebase/firestore';

const env = import.meta.env;

/** True once the VITE_FIREBASE_* variables are set (see .env.example). */
export const firebaseConfigured = Boolean(
  env.VITE_FIREBASE_API_KEY && env.VITE_FIREBASE_PROJECT_ID,
);

// Placeholders keep the SDK from throwing at import time so the UI can show setup help.
export const firebaseConfig = {
  apiKey: (env.VITE_FIREBASE_API_KEY as string) || 'missing-api-key',
  authDomain: (env.VITE_FIREBASE_AUTH_DOMAIN as string) || 'missing.firebaseapp.com',
  projectId: (env.VITE_FIREBASE_PROJECT_ID as string) || 'missing-project',
  storageBucket: (env.VITE_FIREBASE_STORAGE_BUCKET as string) || undefined,
  messagingSenderId: (env.VITE_FIREBASE_MESSAGING_SENDER_ID as string) || undefined,
  appId: (env.VITE_FIREBASE_APP_ID as string) || undefined,
};

export const app: FirebaseApp = initializeApp(firebaseConfig);
export const auth = getAuth(app);

/**
 * Firestore with offline persistence (IndexedDB, multi-tab).
 * Writes made while offline are queued and synced automatically on reconnect.
 */
export const db: Firestore = initializeFirestore(app, {
  localCache: persistentLocalCache({ tabManager: persistentMultipleTabManager() }),
});

/**
 * Creates a Firebase Auth account for a rental phone WITHOUT signing the admin out.
 * Uses a throw-away secondary app instance ("SecondaryWorker") with in-memory auth,
 * so the primary admin session is never replaced.
 */
export async function provisionDeviceAccount(email: string, password: string): Promise<string> {
  const name = 'SecondaryWorker';
  const secondary = getApps().some((a) => a.name === name)
    ? getApp(name)
    : initializeApp(firebaseConfig, name);
  const secondaryAuth = initializeAuthOnce(secondary);
  try {
    const cred = await createUserWithEmailAndPassword(secondaryAuth, email, password);
    const uid = cred.user.uid;
    await signOut(secondaryAuth);
    return uid;
  } finally {
    await deleteApp(secondary).catch(() => undefined);
  }
}

/** Checks a rental phone's email + password (without touching the admin session); returns its uid. */
export async function checkDeviceCredentials(email: string, password: string): Promise<string> {
  const name = 'SecondaryWorker';
  const secondary = getApps().some((a) => a.name === name) ? getApp(name) : initializeApp(firebaseConfig, name);
  const secondaryAuth = initializeAuthOnce(secondary);
  try {
    const cred = await signInWithEmailAndPassword(secondaryAuth, email, password);
    await signOut(secondaryAuth);
    return cred.user.uid;
  } finally {
    await deleteApp(secondary).catch(() => undefined);
  }
}

function initializeAuthOnce(a: FirebaseApp) {
  try {
    return initializeAuth(a, { persistence: inMemoryPersistence });
  } catch {
    return getAuth(a);
  }
}
