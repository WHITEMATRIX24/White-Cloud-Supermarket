import { ThemeModeToggle } from '@/components/themes/theme-mode-toggle';
import { BrandMark } from '@/components/brand/brand-mark';
import { EnrollmentForm } from '@/features/operations/components/enrollment-form';
import type { Metadata } from 'next';

export const metadata: Metadata = {
  title: 'Staff enrollment',
  robots: { index: false, follow: false }
};

export default function EnrollmentPage() {
  return (
    <main className='bg-muted flex min-h-dvh items-center justify-center p-6'>
      <section className='bg-card border-border w-full max-w-lg rounded-2xl border p-7 sm:p-10'>
        <div className='mb-7 flex items-center justify-between gap-4'>
          <BrandMark variant='horizontal' lightSurface className='w-48' />
          <ThemeModeToggle />
        </div>
        <h1 className='mb-2 text-2xl font-semibold'>Staff enrollment</h1>
        <p className='text-muted-foreground mb-6 text-sm'>
          Use the one-time code from your administrator to set a password.
        </p>
        <EnrollmentForm />
      </section>
    </main>
  );
}
