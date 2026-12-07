'use client';

import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import Link from 'next/link';
import { useState, useSyncExternalStore, type SubmitEvent } from 'react';

const subscribe = () => () => undefined;

export function EnrollmentForm() {
  const hydrated = useSyncExternalStore(
    subscribe,
    () => true,
    () => false
  );
  const [pending, setPending] = useState(false);
  const [problem, setProblem] = useState('');
  const [completed, setCompleted] = useState<{ authenticator_uri: string | null }>();

  async function submit(event: SubmitEvent<HTMLFormElement>) {
    event.preventDefault();
    if (pending) return;
    const fields = new FormData(event.currentTarget);
    setPending(true);
    setProblem('');
    try {
      const response = await fetch('/api/admin/enrollment', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(Object.fromEntries(fields))
      });
      if (response.ok) setCompleted(await response.json());
      else if (response.status === 429) setProblem('Too many attempts. Wait before trying again.');
      else if (response.status >= 500) setProblem('Enrollment is temporarily unavailable.');
      else setProblem('Check the login and code or ask your administrator for a new code.');
    } catch {
      setProblem('Unable to confirm enrollment. Try again or contact your administrator.');
    } finally {
      setPending(false);
    }
  }

  if (completed) {
    return (
      <section className='grid gap-4' aria-label='Enrollment result'>
        <p role='status'>Your password is set.</p>
        {completed.authenticator_uri && (
          <>
            <p>Open or import this setup URI in your authenticator before leaving this page.</p>
            <output className='bg-muted rounded-md p-3 font-mono break-all'>
              {completed.authenticator_uri}
            </output>
          </>
        )}
        <Link href='/login' className='text-primary underline'>
          Continue to Admin sign in
        </Link>
      </section>
    );
  }

  return (
    <form method='post' onSubmit={submit} className='grid gap-4'>
      <Label htmlFor='enrollment-login'>Username</Label>
      <Input
        id='enrollment-login'
        name='login_name'
        autoComplete='username'
        minLength={3}
        maxLength={64}
        required
      />
      <Label htmlFor='enrollment-code'>One-time enrollment code</Label>
      <Input
        id='enrollment-code'
        name='enrollment_code'
        autoComplete='off'
        type='password'
        pattern='[a-f0-9]{64}'
        required
      />
      <Label htmlFor='enrollment-password'>New password</Label>
      <Input
        id='enrollment-password'
        name='password'
        autoComplete='new-password'
        type='password'
        minLength={15}
        maxLength={256}
        required
      />
      {problem && (
        <p role='alert' className='text-destructive'>
          {problem}
        </p>
      )}
      <Button type='submit' disabled={!hydrated || pending}>
        Set password
      </Button>
    </form>
  );
}
