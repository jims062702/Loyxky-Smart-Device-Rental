import { useEffect, useState } from 'react';
import {
  onSnapshot,
  type DocumentReference,
  type Query,
} from 'firebase/firestore';

export interface Live<T> {
  data: T;
  loading: boolean;
  error: Error | null;
  fromCache: boolean;
}

/** Live query (served from the offline cache first, then the server). */
export function useCollection<T>(query: Query | null, deps: unknown[] = []): Live<T[]> {
  const [state, setState] = useState<Live<T[]>>({ data: [], loading: true, error: null, fromCache: true });
  useEffect(() => {
    if (!query) {
      setState({ data: [], loading: false, error: null, fromCache: true });
      return;
    }
    return onSnapshot(
      query,
      { includeMetadataChanges: true },
      (snap) =>
        setState({
          data: snap.docs.map((d) => ({ ...(d.data() as object), id: d.id }) as T),
          loading: false,
          error: null,
          fromCache: snap.metadata.fromCache,
        }),
      (error) => setState((s) => ({ ...s, loading: false, error })),
    );
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, deps);
  return state;
}

export function useDocument<T>(ref: DocumentReference | null, deps: unknown[] = []): Live<T | null> {
  const [state, setState] = useState<Live<T | null>>({ data: null, loading: true, error: null, fromCache: true });
  useEffect(() => {
    if (!ref) {
      setState({ data: null, loading: false, error: null, fromCache: true });
      return;
    }
    return onSnapshot(
      ref,
      { includeMetadataChanges: true },
      (snap) =>
        setState({
          data: snap.exists() ? ({ ...(snap.data() as object), id: snap.id } as T) : null,
          loading: false,
          error: null,
          fromCache: snap.metadata.fromCache,
        }),
      (error) => setState((s) => ({ ...s, loading: false, error })),
    );
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, deps);
  return state;
}
