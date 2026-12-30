import { useState } from 'react';

export function DecisionNote({ value, onChange, disabled, choices, label = 'Add a note' }: {
  value: string;
  onChange: (value: string) => void;
  disabled: boolean;
  choices?: string[];
  label?: string;
}) {
  const [custom, setCustom] = useState(false);
  return (
    <details className='text-sm'>
      <summary className='cursor-pointer font-medium text-primary'>{label}</summary>
      {choices && <div className='mt-2 flex flex-wrap gap-2'>
        {choices.map(choice => (
          <button type='button' key={choice} disabled={disabled}
            className='rounded-lg border px-3 py-2 aria-pressed:bg-primary aria-pressed:text-primary-foreground'
            aria-pressed={value === choice && !custom}
            onClick={() => { setCustom(false); onChange(value === choice ? '' : choice); }}>
            {choice}
          </button>
        ))}
        <button type='button' disabled={disabled} className='rounded-lg border px-3 py-2'
          onClick={() => { setCustom(true); if (!custom) onChange(''); }}>Other</button>
      </div>}
      {(!choices || custom) && <textarea aria-label={label} value={value} disabled={disabled}
        maxLength={500} rows={2} onChange={event => onChange(event.target.value)}
        className='mt-2 w-full rounded-lg border bg-background p-2' />}
    </details>
  );
}
