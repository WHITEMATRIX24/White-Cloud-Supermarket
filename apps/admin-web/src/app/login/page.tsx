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
    <main className='bg-background grid min-h-dvh lg:grid-cols-[minmax(0,2fr)_minmax(0,3fr)]'>
      <aside className='hidden items-center justify-center bg-[var(--wc-primary)] p-12 lg:flex'>
        <BrandMark className='w-full max-w-[350px] rounded-none' />
      </aside>
      <section className='mx-auto flex w-full max-w-md flex-col justify-center px-6 py-10 sm:px-10'>
        <BrandMark variant='horizontal' className='mb-8 w-48 lg:hidden' />
        <h1 className='text-foreground mb-2 text-3xl font-semibold tracking-tight'>
          Admin sign in
        </h1>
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
