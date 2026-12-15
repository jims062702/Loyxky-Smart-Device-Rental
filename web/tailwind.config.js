/** @type {import('tailwindcss').Config} */
export default {
  content: ['./index.html', './src/**/*.{ts,tsx}'],
  theme: {
    extend: {
      colors: {
        ink: {
          950: '#060A14',
          900: '#0B1220',
          850: '#0F1729',
          800: '#141E33',
          700: '#1E2A44',
          600: '#2B3A5A',
        },
        brand: {
          300: '#5EEAD4',
          400: '#2DD4BF',
          500: '#14B8A6',
          sky: '#0EA5E9',
        },
      },
      fontFamily: {
        sans: ['Inter', 'ui-sans-serif', 'system-ui', 'Segoe UI', 'Roboto', 'sans-serif'],
        mono: ['"JetBrains Mono"', 'ui-monospace', 'SFMono-Regular', 'Menlo', 'monospace'],
      },
      boxShadow: {
        glow: '0 0 0 1px rgba(45,212,191,.25), 0 10px 40px -10px rgba(14,165,233,.35)',
        danger: '0 0 0 1px rgba(239,68,68,.45), 0 10px 40px -12px rgba(239,68,68,.55)',
      },
    },
  },
  plugins: [],
};
