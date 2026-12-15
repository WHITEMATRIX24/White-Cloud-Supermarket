'use client';

export function RecordPageSize({
  size,
  onChange,
  paginated = true,
  disabled = false,
  include100 = false
}: {
  size: number;
  onChange: (size: number) => void;
  paginated?: boolean;
  disabled?: boolean;
  include100?: boolean;
}) {
  return (
    <label className='mr-auto flex items-center gap-2 text-sm text-muted-foreground'>
      {paginated ? 'Per page' : 'Record limit'}
      <select
        className='h-8 rounded-md border bg-background px-2 text-sm text-foreground'
        value={size}
        disabled={disabled}
        onChange={(event) => onChange(Number(event.target.value))}
      >
        {[...new Set([12, 24, 48, 96, ...(include100 ? [100] : []), size])]
          .toSorted((a, b) => a - b)
          .map((n) => (
            <option key={n} value={n}>
              {n}
            </option>
          ))}
      </select>
    </label>
  );
}
