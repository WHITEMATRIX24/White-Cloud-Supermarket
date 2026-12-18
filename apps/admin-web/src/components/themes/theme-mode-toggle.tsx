'use client';

import { Icons } from '@/components/icons';
import { useTheme } from 'next-themes';
import { Button } from '@/components/ui/button';
import { useEffect } from 'react';

export function ThemeModeToggle() {
  const { setTheme, resolvedTheme } = useTheme();
  const toggle = () => setTheme(resolvedTheme === 'dark' ? 'light' : 'dark');

  useEffect(() => {
    function onKeyDown(event: KeyboardEvent) {
      const target = event.target as HTMLElement | null;
      if (!(event.ctrlKey || event.metaKey) || !event.shiftKey || event.key.toLowerCase() !== 'd' ||
          target?.closest('input, textarea, select, [contenteditable=true]')) return;
      event.preventDefault();
      setTheme(resolvedTheme === 'dark' ? 'light' : 'dark');
    }
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [resolvedTheme, setTheme]);

  return (
    <Button type='button' variant='outline' size='sm' onClick={toggle}
      aria-label='Toggle light or dark mode' title='Switch light / dark mode (Ctrl+Shift+D)'
      className='gap-2 text-foreground'>
      <Icons.moon className='size-4 dark:hidden' aria-hidden='true' />
      <Icons.sun className='hidden size-4 dark:block' aria-hidden='true' />
      <span className='hidden sm:inline dark:sm:hidden'>Dark</span>
      <span className='hidden dark:sm:inline'>Light</span>
    </Button>
  );
}
