'use client';

import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Icons } from '@/components/icons';
import { useState, useSyncExternalStore } from 'react';
import type { SubmitEvent } from 'react';

const subscribe = () => () => undefined;

export function LoginForm() {
  const ready = useSyncExternalStore(
    subscribe,
    () => true,
    () => false
  );
  const [pending, setPending] = useState(false);
  const [problem, setProblem] = useState('');
  const [showPassword, setShowPassword] = useState(false);
  async function submit(event: SubmitEvent<HTMLFormElement>) {
    event.preventDefault();
    if (pending) return;
    const fields = new FormData(event.currentTarget);
    setPending(true);
    setProblem('');
    try {
      const result = await fetch('/api/admin/session', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(Object.fromEntries(fields))
      });
      if (result.ok) {
        window.location.replace('/dashboard/overview');
        return;
      }
      setProblem(
        result.status === 403
          ? 'This account needs an authorized Manager or Super Admin assignment.'
          : result.status === 429
            ? 'Too many attempts. Wait before trying again.'
            : result.status >= 500
              ? 'The sign-in service is unavailable. Try again shortly.'
              : 'Check your username, password and authenticator code.'
      );
    } catch {
      setProblem('Unable to reach the sign-in service. Try again shortly.');
    } finally {
      setPending(false);
    }
  }

  return (
    <form
      className='flex flex-col gap-4 text-[#17153b] dark:text-foreground [&_input]:h-11 [&_input]:rounded-lg [&_input]:border-[#c8c4e1] [&_input]:bg-[#fcfbff] dark:[&_input]:border-border dark:[&_input]:bg-background dark:[&_input]:text-foreground'
      method='post'
      onSubmit={submit}
    >
      <div className='grid gap-2'>
        <Label htmlFor='staff-name'>Username</Label>
        <div className='relative'>
          <Icons.account
            className='pointer-events-none absolute top-3 left-3 size-5 text-[#535381] dark:text-muted-foreground'
            aria-hidden='true'
          />
          <Input
            id='staff-name'
            name='login_name'
            autoComplete='username'
            maxLength={64}
            placeholder='Staff username'
            className='pl-10'
            required
          />
        </div>
      </div>
      <div className='grid gap-2'>
        <Label htmlFor='staff-password'>Password</Label>
        <div className='relative'>
          <Icons.lock
            className='pointer-events-none absolute top-3 left-3 size-5 text-[#535381] dark:text-muted-foreground'
            aria-hidden='true'
          />
          <Input
            id='staff-password'
            name='password'
            type={showPassword ? 'text' : 'password'}
            autoComplete='current-password'
            maxLength={256}
            className='px-10'
            required
          />
          <Button
            type='button'
            variant='ghost'
            size='icon'
            className='absolute top-1 right-1 text-[#535381] dark:text-muted-foreground'
            aria-label={showPassword ? 'Hide password' : 'Show password'}
            onClick={() => setShowPassword((visible) => !visible)}
          >
            <Icons.eyeOff aria-hidden='true' />
          </Button>
        </div>
      </div>
      <div className='grid gap-2'>
        <Label htmlFor='staff-code'>Multi-factor authentication</Label>
        <p id='staff-code-help' className='text-sm text-[#535381] dark:text-muted-foreground'>
          Enter the six-digit code from your authenticator app.
        </p>
        <div className='relative'>
          <Icons.phone
            className='pointer-events-none absolute top-3 left-3 size-5 text-[#535381] dark:text-muted-foreground'
            aria-hidden='true'
          />
          <Input
            id='staff-code'
            name='totp_code'
            inputMode='numeric'
            autoComplete='one-time-code'
            pattern='[0-9]{6}'
            maxLength={6}
            aria-describedby='staff-code-help'
            placeholder='Enter six-digit code'
            className='pl-10'
            required
          />
        </div>
      </div>
      {problem && (
        <p role='alert' className='text-destructive text-sm'>
          {problem}
        </p>
      )}
      <Button
        type='submit'
        disabled={!ready || pending}
        className='h-12 rounded-lg bg-[linear-gradient(110deg,#5246af,#2c276f)] text-base font-semibold text-white shadow-sm dark:bg-none dark:bg-primary dark:text-primary-foreground'
      >
        <Icons.login aria-hidden='true' />
        {pending ? 'Signing in…' : 'Sign in'}
      </Button>
    </form>
  );
}
