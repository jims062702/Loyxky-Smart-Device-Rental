/**
 * Runs before React loads: it must stay the first import in main.tsx.
 * (The Firebase cookie fix lives in index.html, because in production Firebase loads before this file.)
 */

// Development only. React prints "Download the React DevTools…" when the only DevTools hook on the page
// is the one Vite's Fast Refresh installs. Marking that hook as a full one silences the message and
// keeps Fast Refresh working. The real React DevTools extension brings its own hook and is left alone.
if (import.meta.env.DEV) {
  const hook = (window as unknown as { __REACT_DEVTOOLS_GLOBAL_HOOK__?: { checkDCE?: unknown } })
    .__REACT_DEVTOOLS_GLOBAL_HOOK__;
  if (hook && typeof hook.checkDCE !== 'function') hook.checkDCE = () => {};
}

export {};
