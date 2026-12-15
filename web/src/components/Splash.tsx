import { useEffect } from 'react';
import { motion } from 'framer-motion';

/**
 * Animated splash: horizontal split centered on screen —
 * logo LEFT of center, "LOYXKY" + "SMART DEVICE RENTAL" RIGHT of center.
 */
export default function Splash({ onDone, durationMs = 2100 }: { onDone: () => void; durationMs?: number }) {
  useEffect(() => {
    const t = window.setTimeout(onDone, durationMs);
    return () => window.clearTimeout(t);
  }, [onDone, durationMs]);

  return (
    <motion.div
      className="fixed inset-0 z-[200] flex items-center justify-center bg-ink-950"
      initial={{ opacity: 1 }}
      exit={{ opacity: 0, transition: { duration: 0.35 } }}
    >
      <motion.div
        className="absolute h-[420px] w-[420px] rounded-full bg-gradient-to-tr from-brand-400/20 to-brand-sky/10 blur-3xl"
        initial={{ scale: 0.4, opacity: 0 }}
        animate={{ scale: 1, opacity: 1 }}
        transition={{ duration: 1.2, ease: 'easeOut' }}
      />
      <div className="relative flex items-center justify-center gap-5 sm:gap-7">
        <motion.img
          src="/logo.svg"
          alt=""
          className="h-20 w-20 drop-shadow-[0_0_24px_rgba(45,212,191,.45)] sm:h-28 sm:w-28"
          initial={{ x: -40, opacity: 0, scale: 0.7, rotate: -8 }}
          animate={{ x: 0, opacity: 1, scale: 1, rotate: 0 }}
          transition={{ type: 'spring', damping: 14, stiffness: 140, delay: 0.1 }}
        />
        <motion.div
          className="h-16 w-px bg-gradient-to-b from-transparent via-brand-400 to-transparent sm:h-24"
          initial={{ scaleY: 0 }}
          animate={{ scaleY: 1 }}
          transition={{ duration: 0.5, delay: 0.45 }}
        />
        <div className="flex flex-col">
          <motion.h1
            className="bg-gradient-to-r from-white via-brand-300 to-brand-sky bg-clip-text text-5xl font-black tracking-tight text-transparent sm:text-7xl"
            initial={{ x: 40, opacity: 0, letterSpacing: '0.3em' }}
            animate={{ x: 0, opacity: 1, letterSpacing: '-0.01em' }}
            transition={{ duration: 0.8, delay: 0.5, ease: [0.16, 1, 0.3, 1] }}
          >
            LOYXKY
          </motion.h1>
          <motion.p
            className="mt-1 text-[11px] font-semibold tracking-[0.35em] text-slate-400 sm:text-sm"
            initial={{ y: 8, opacity: 0 }}
            animate={{ y: 0, opacity: 1 }}
            transition={{ duration: 0.5, delay: 0.95 }}
          >
            SMART DEVICE RENTAL
          </motion.p>
        </div>
      </div>
    </motion.div>
  );
}
