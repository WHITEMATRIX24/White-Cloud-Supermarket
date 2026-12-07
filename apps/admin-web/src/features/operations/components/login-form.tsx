'use client';

import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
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
    <form className='flex flex-col gap-5' method='post' onSubmit={submit}>
      <div className='grid gap-2'>
        <Label htmlFor='staff-name'>Username</Label>
        <Input id='staff-name' name='login_name' autoComplete='username' maxLength={64} required />
      </div>
      <div className='grid gap-2'>
        <Label htmlFor='staff-password'>Password</Label>
        <Input
          id='staff-password'
          name='password'
          type='password'
          autoComplete='current-password'
          maxLength={256}
          required
        />
      </div>
      <div className='grid gap-2'>
        <Label htmlFor='staff-code'>Authenticator code</Label>
        <Input
          id='staff-code'
          name='totp_code'
          inputMode='numeric'
          autoComplete='one-time-code'
          pattern='[0-9]{6}'
          maxLength={6}
          required
        />
      </div>
      {problem && (
        <p role='alert' className='text-destructive text-sm'>
          {problem}
        </p>
      )}
      <Button type='submit' disabled={!ready || pending}>
        {pending ? 'Signing in…' : 'Sign in'}
      </Button>
    </form>
  );
}
