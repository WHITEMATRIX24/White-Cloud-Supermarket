import type { Metadata } from 'next';
import Link from 'next/link';
import { BrandMark } from '@/components/brand/brand-mark';
import { LoginForm } from '@/features/operations/components/login-form';

export const metadata: Metadata = {
  title: 'Admin sign in',
  robots: { index: false, follow: false }
};

export default function LoginPage() {
  return (
    <main className='bg-muted flex min-h-dvh items-center justify-center p-6'>
      <section className='bg-card border-border w-full max-w-md rounded-2xl border p-7 shadow-sm sm:p-10'>
        <BrandMark variant='horizontal' className='mb-9 w-56' />
        <h1 className='text-foreground mb-2 text-2xl font-semibold'>Admin sign in</h1>
        <p className='text-muted-foreground mb-7 text-sm'>
          Use your staff account and authenticator code.
        </p>
        <LoginForm />
        <Link href='/enrollment' className='text-primary mt-4 inline-block text-sm underline'>
          Set up a Staff credential
        </Link>
      </section>
    </main>
  );
}
