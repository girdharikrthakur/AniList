import { useId } from 'react';
import { CustomSelect } from '../CustomDropdown';

export function Field({
  label,
  value,
  onChange,
  type = 'text',
  step,
  placeholder,
}: {
  label: string;
  value: string;
  onChange: (val: string) => void;
  type?: string;
  step?: string;
  placeholder?: string;
}) {
  const inputId = useId();
  return (
    <div>
      <label htmlFor={inputId} className="mb-1 block text-xs font-semibold text-slate-600 dark:text-slate-300">
        {label}
      </label>
      <input
        id={inputId}
        type={type}
        step={step}
        placeholder={placeholder}
        value={value}
        onChange={(e) => onChange(e.target.value)}
        className="w-full rounded-lg border border-slate-200 dark:border-slate-700 bg-white dark:bg-slate-900 px-3 py-1.5 text-sm text-slate-900 dark:text-slate-100 focus:border-amber-500 focus:outline-none"
      />
    </div>
  );
}

export function SelectField({
  label,
  value,
  options,
  onChange,
}: {
  label: string;
  value: string;
  options: string[];
  onChange: (val: string) => void;
}) {
  return (
    <div>
      <label className="mb-1 block text-xs font-semibold text-slate-600 dark:text-slate-300">
        {label}
      </label>
      <CustomSelect
        value={value}
        onChange={onChange}
        options={options.map((o) => ({
          value: o,
          label: o || '— Unspecified —',
        }))}
        placement="auto"
        size="md"
        className="w-full"
      />
    </div>
  );
}
