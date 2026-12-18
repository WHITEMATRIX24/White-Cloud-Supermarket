'use client';

import { BrandMark } from '@/components/brand/brand-mark';
import { Button } from '@/components/ui/button';

export default function DashboardError({ reset }: { reset: () => void }) {
  return (
    <div
      className='bg-card mx-auto my-12 grid w-full max-w-lg gap-4 rounded-xl border p-6'
      role='alert'
    >
      <BrandMark variant='horizontal' lightSurface className='w-44' />
      <h1 className='text-xl font-semibold'>Workspace unavailable</h1>
      <p className='text-muted-foreground text-sm'>
        The service could not load this workspace. Try again.
      </p>
      <Button onClick={reset}>Retry</Button>
    </div>
  );
}
