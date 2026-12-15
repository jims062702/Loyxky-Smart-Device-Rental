import colors from 'tailwindcss/colors';

/** @type {import('tailwindcss').Config} */
export default {
  content: ['./index.html', './src/**/*.{ts,tsx}'],
  theme: {
    extend: {
      colors: {
        // Neutral greys everywhere (no blue tint).
        slate: colors.zinc,
        ink: {
          950: '#09090B', // page
          900: '#0D0D10', // inputs, insets
          850: '#111114', // cards, dialogs
          800: '#18181B', // raised, hover
          700: '#27272A',
          600: '#3F3F46',
        },
        // Brand teal from the logo: used sparingly (focus, links, small accents).
        brand: {
          300: '#5EEAD4',
          400: '#2DD4BF',
          500: '#14B8A6',
          sky: '#0EA5E9',
        },
      },
      fontFamily: {
        sans: ['"Inter Variable"', 'Inter', 'ui-sans-serif', 'system-ui', 'Segoe UI', 'Roboto', 'sans-serif'],
        mono: ['ui-monospace', 'SFMono-Regular', 'Cascadia Mono', 'Menlo', 'monospace'],
      },
    },
  },
  plugins: [],
};
