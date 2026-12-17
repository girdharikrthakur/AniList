/** @type {import('tailwindcss').Config} */
export default {
  darkMode: ['class'],
  content: ['./index.html', './src/**/*.{ts,tsx}'],
  theme: {
    extend: {
      colors: {
        brand: {
          50: '#fff7ed',
          100: '#ffedd5',
          200: '#fed7aa',
          300: '#fdba74',
          400: '#fb923c',
          500: '#f97316',
          600: '#ea580c', // Primary Dark Orange
          700: '#c2410c',
          800: '#9a3412',
          900: '#7c2d12',
          950: '#431407',
        },
        m3: {
          canvas: '#090d14',
          'surface-lowest': '#0b0f17',
          'surface-low': '#0f141f',
          surface: '#141b29',
          'surface-high': '#1c2436',
          'surface-highest': '#243048',
          outline: 'rgba(255, 255, 255, 0.08)',
          'outline-strong': 'rgba(255, 255, 255, 0.16)',
        },
      },
      fontFamily: {
        sans: ['Inter', 'system-ui', '-apple-system', 'sans-serif'],
        mono: ['JetBrains Mono', 'ui-monospace', 'monospace'],
      },
      boxShadow: {
        xs: '0 1px 2px 0 rgba(0, 0, 0, 0.05)',
        'm3-sm': '0 1px 2px 0 rgba(0, 0, 0, 0.25)',
        'm3-md': '0 4px 12px 0 rgba(0, 0, 0, 0.35)',
        'm3-lg': '0 8px 24px -4px rgba(0, 0, 0, 0.45)',
      },
      backdropBlur: {
        xs: '2px',
      },
      keyframes: {
        'page-enter': {
          '0%': { opacity: '0', transform: 'translateY(8px)' },
          '100%': { opacity: '1', transform: 'translateY(0)' },
        },
        'tab-enter': {
          '0%': { opacity: '0', transform: 'scale(0.995)' },
          '100%': { opacity: '1', transform: 'scale(1)' },
        },
        'modal-backdrop-enter': {
          '0%': { opacity: '0', backdropFilter: 'blur(0px)' },
          '100%': { opacity: '1', backdropFilter: 'blur(6px)' },
        },
        'modal-dialog-enter': {
          '0%': { opacity: '0', transform: 'scale(0.96) translateY(8px)' },
          '100%': { opacity: '1', transform: 'scale(1) translateY(0)' },
        },
        'drawer-slide-in': {
          '0%': { transform: 'translateX(100%)' },
          '100%': { transform: 'translateX(0)' },
        },
        'table-page-swap': {
          '0%': { opacity: '0.4', transform: 'translateY(3px)' },
          '100%': { opacity: '1', transform: 'translateY(0)' },
        },
        'slide-up': {
          '0%': { opacity: '0', transform: 'translateY(16px)' },
          '100%': { opacity: '1', transform: 'translateY(0)' },
        },
        'toast-enter': {
          '0%': { opacity: '0', transform: 'translateY(12px) scale(0.95)' },
          '100%': { opacity: '1', transform: 'translateY(0) scale(1)' },
        },
        'fade-in': {
          '0%': { opacity: '0', transform: 'translateY(4px)' },
          '100%': { opacity: '1', transform: 'translateY(0)' },
        },
        'scale-in': {
          '0%': { opacity: '0', transform: 'scale(0.96) translateY(10px)' },
          '100%': { opacity: '1', transform: 'scale(1) translateY(0)' },
        },
      },
      animation: {
        'page-enter': 'page-enter 200ms cubic-bezier(0.16, 1, 0.3, 1) forwards',
        'tab-enter': 'tab-enter 160ms cubic-bezier(0.16, 1, 0.3, 1) forwards',
        'modal-backdrop': 'modal-backdrop-enter 220ms ease-out forwards',
        'modal-dialog': 'modal-dialog-enter 240ms cubic-bezier(0.16, 1, 0.3, 1) forwards',
        'drawer-slide': 'drawer-slide-in 260ms cubic-bezier(0.32, 0.72, 0, 1) forwards',
        'table-swap': 'table-page-swap 160ms ease-out forwards',
        'slide-up': 'slide-up 200ms cubic-bezier(0.16, 1, 0.3, 1) forwards',
        'toast-enter': 'toast-enter 200ms cubic-bezier(0.16, 1, 0.3, 1) forwards',
        'fade-in': 'fade-in 180ms ease-out forwards',
        'scale-in': 'scale-in 240ms cubic-bezier(0.16, 1, 0.3, 1) forwards',
      },
    },
  },
  plugins: [],
};
