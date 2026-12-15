/** The shop logo (public/logo.webp). `glow` adds the cyan/orange halo from the shield behind it. */
export default function Logo({ className = 'h-9 w-9', glow = false }: { className?: string; glow?: boolean }) {
  return (
    <span className={`relative inline-grid shrink-0 place-items-center ${className}`}>
      {glow && (
        <span
          aria-hidden
          className="pointer-events-none absolute -inset-1/3 rounded-full bg-[radial-gradient(circle_at_28%_55%,rgba(34,211,238,0.30),transparent_58%),radial-gradient(circle_at_72%_55%,rgba(251,146,60,0.24),transparent_58%)] blur-xl"
        />
      )}
      <img
        src="/logo.webp"
        alt=""
        draggable={false}
        className="relative h-full w-full select-none object-contain drop-shadow-[0_6px_14px_rgba(0,0,0,0.55)]"
      />
    </span>
  );
}
