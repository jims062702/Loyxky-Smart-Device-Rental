import { useEffect } from 'react';
import { motion } from 'framer-motion';
import Logo from './Logo';

/** Splash: logo left of center, "LOYXKY" and "SMART DEVICE RENTAL" right of center. */
export default function Splash({ onDone, durationMs = 1300 }: { onDone: () => void; durationMs?: number }) {
  useEffect(() => {
    const t = window.setTimeout(onDone, durationMs);
    return () => window.clearTimeout(t);
  }, [onDone, durationMs]);

  return (
    <motion.div
      className="fixed inset-0 z-[200] flex items-center justify-center bg-ink-950"
      exit={{ opacity: 0, transition: { duration: 0.25 } }}
    >
      <motion.div
        className="flex items-center gap-4 sm:gap-5"
        initial={{ opacity: 0, y: 4 }}
        animate={{ opacity: 1, y: 0 }}
        transition={{ duration: 0.4, ease: 'easeOut' }}
      >
        <Logo className="h-16 w-16 sm:h-20 sm:w-20" glow />
        <span className="h-10 w-px bg-white/10" />
        <div>
          <h1 className="text-2xl font-semibold tracking-tight sm:text-3xl">LOYXKY</h1>
          <p className="mt-0.5 text-[10px] font-medium tracking-[0.22em] text-zinc-500 sm:text-[11px]">SMART DEVICE RENTAL</p>
        </div>
      </motion.div>
    </motion.div>
  );
}
