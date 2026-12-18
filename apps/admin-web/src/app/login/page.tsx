import type { Metadata } from 'next';
import Link from 'next/link';
import Image from 'next/image';
import { BrandMark } from '@/components/brand/brand-mark';
import { Icons } from '@/components/icons';
import { ThemeModeToggle } from '@/components/themes/theme-mode-toggle';
import { LoginForm } from '@/features/operations/components/login-form';

export const metadata: Metadata = {
  title: 'Admin sign in',
  robots: { index: false, follow: false }
};

export default function LoginPage() {
  return (
    <main className='relative isolate grid min-h-dvh overflow-hidden bg-[linear-gradient(135deg,#5143ae_0%,#242566_43%,#302d82_74%,#5142ab_100%)] px-5 py-8 lg:px-12'>
      <div
        aria-hidden='true'
        className='pointer-events-none absolute -right-32 -top-64 -z-10 h-[34rem] w-[53rem] -rotate-18 rounded-[50%] bg-[linear-gradient(100deg,#352c87,#29d9db)] opacity-80'
      />
      <div
        aria-hidden='true'
        className='pointer-events-none absolute -bottom-85 -left-44 -z-10 h-[41rem] w-[85rem] -rotate-12 rounded-[50%] bg-[linear-gradient(100deg,#54e4e3,#4b43a5_42%,#211d65)]'
      />
      <div className='mx-auto grid w-full max-w-[1390px] items-center gap-10 lg:grid-cols-[1.3fr_1fr] xl:gap-16'>
        <aside className='hidden flex-col text-white lg:flex'>
          <BrandMark variant='horizontal' transparent className='w-[255px]' />
          <p className='mt-2 text-xs font-bold tracking-[0.24em]'>CLOUD SUPERMARKET</p>
          <span className='mt-8 h-1 w-10 rounded-full bg-[#52eee3]' />
          <p className='mt-4 max-w-[690px] text-3xl leading-tight font-extrabold tracking-tight xl:text-4xl'>
            Operate, manage, and grow your supermarket{' '}
            <span className='text-[#58f2e2]'>in the cloud</span>
          </p>
          <p className='mt-3 max-w-lg text-base leading-relaxed text-[#e4e0ff]'>
            Manage orders, inventory, deliveries and store operations in White Cloud Admin.
          </p>
          <Image
            src='/editorial/admin-operations.webp'
            alt=''
            width={1200}
            height={800}
            className='mt-1 h-auto max-h-[45vh] w-full object-contain'
            unoptimized
          />
          <div className='grid grid-cols-4 divide-x divide-white/20 text-center text-sm font-semibold'>
            {(
              [
                ['dashboard', 'Analytics'],
                ['calendar', 'Delivery'],
                ['product', 'Inventory'],
                ['workspace', 'Operations']
              ] as const
            ).map(([icon, label]) => {
              const Graphic = Icons[icon];
              return (
                <div key={label} className='grid place-items-center gap-2 px-1'>
                  <span className='rounded-xl border border-white/20 bg-white/15 p-2'>
                    <Graphic className='size-6 text-[#b9faf5]' aria-hidden='true' />
                  </span>
                  {label}
                </div>
              );
            })}
          </div>
        </aside>
        <section className='mx-auto w-full max-w-[475px] relative rounded-[20px] border border-white bg-[#fbfaff] p-6 text-[#17153b] shadow-[0_16px_48px_#19175250] dark:border-border dark:bg-card dark:text-foreground sm:p-9'>
          <div className='mb-4 flex justify-end'><ThemeModeToggle /></div>
          <div className='mb-6 grid justify-items-center text-center'>
            <BrandMark variant='horizontal' lightSurface className='w-48' />
            <p className='mt-2 text-[10px] font-bold tracking-[0.22em] text-[#393086] dark:text-primary'>
              CLOUD SUPERMARKET
            </p>
            <h1 className='mt-4 text-3xl font-semibold tracking-tight'>White Cloud Admin</h1>
            <p className='mt-1 text-sm font-medium text-[#535381] dark:text-muted-foreground'>
              Control center for supermarket operations
            </p>
          </div>
          <div className='mb-5 flex items-center gap-3'>
            <span className='rounded-xl bg-[#d7f7f6] p-3 text-[#006e6d]'>
              <Icons.lock className='size-5' aria-hidden='true' />
            </span>
            <div>
              <h2 className='text-lg font-semibold'>Secure sign in</h2>
              <p className='text-sm text-[#535381] dark:text-muted-foreground'>
                Use your staff account and authenticator code.
              </p>
            </div>
          </div>
          <LoginForm />
          <Link
            href='/enrollment'
            className='mt-5 block text-center text-sm font-semibold text-[#392b94] dark:text-primary underline'
          >
            Set up a Staff credential
          </Link>
        </section>
      </div>
    </main>
  );
}
