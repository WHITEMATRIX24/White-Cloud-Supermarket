import { BrandMark } from '@/components/brand/brand-mark';

export default function Loading() {
  return (
    <div
      role='status'
      className='text-muted-foreground flex min-h-48 flex-1 flex-col items-center justify-center gap-4 p-6 text-brand-supporting'
    >
      <BrandMark decorative variant='horizontal' lightSurface className='w-40' />
      <span>Loading dashboard</span>
    </div>
  );
}
