'use client';

import { GlobalSearch, OperationalAlerts } from './global-tools';
import { BrandMark } from '@/components/brand/brand-mark';
import { Icons } from '@/components/icons';
import { Button } from '@/components/ui/button';
import { ThemeModeToggle } from '@/components/themes/theme-mode-toggle';
import {
  Sidebar,
  SidebarContent,
  SidebarFooter,
  SidebarGroup,
  SidebarGroupLabel,
  SidebarHeader,
  SidebarInset,
  SidebarMenu,
  SidebarMenuButton,
  SidebarMenuItem,
  SidebarProvider,
  SidebarRail,
  SidebarTrigger,
  useSidebar
} from '@/components/ui/sidebar';
import { sections, sectionFor, destination } from '@/features/operations/api/admin-navigation';
import type { Store } from '@/features/operations/api/session';
import Link from 'next/link';
import { usePathname, useRouter, useSearchParams } from 'next/navigation';
import { useQueryClient } from '@tanstack/react-query';
import { useState, type ReactNode } from 'react';

export function AdminShell({
  children,
  identity,
  name,
  role,
  stores,
  open
}: {
  children: ReactNode;
  identity: string;
  name: string;
  role: 'Manager' | 'Super Admin';
  stores: Store[];
  open: boolean;
}) {
  return (
    <SidebarProvider
      defaultOpen={open}
      className='h-dvh [--sidebar:var(--wc-deep-indigo)] [--sidebar-accent:#444379] [--sidebar-accent-foreground:white] [--sidebar-foreground:#f3f2fa] [--sidebar-ring:var(--wc-accent)]'
    >
      <a
        href='#main-content'
        className='bg-background sr-only rounded p-2 focus:not-sr-only focus:absolute focus:z-50'
      >
        Skip to content
      </a>
      <Navigation role={role} />
      <SidebarInset id='main-content' className='min-w-0 overflow-hidden'>
        <WorkspaceHeader identity={identity} name={name} role={role} stores={stores} />
        <div className='admin-workspace flex min-h-0 flex-1 flex-col overflow-y-auto bg-background text-foreground'>
          {children}
        </div>
      </SidebarInset>
    </SidebarProvider>
  );
}

function Navigation({ role }: { role: 'Manager' | 'Super Admin' }) {
  const { state, isMobile, setOpenMobile } = useSidebar();
  const path = usePathname();
  const store = useSearchParams().get('store');
  const active = sectionFor(path.split('/').at(-1) ?? '')?.id;
  const scoped = (id: string) => destination(store ?? undefined, id);
  return (
    <Sidebar collapsible='icon' variant='inset'>
      <SidebarHeader className='border-b border-white/10 px-4 py-5 group-data-[collapsible=icon]:px-1'>
        <Link href={scoped('overview')} aria-label='White Cloud Admin overview'
          className='flex min-w-0 flex-col items-start gap-2 group-data-[collapsible=icon]:items-center'>
          <BrandMark
            decorative
            transparent
            variant={state === 'collapsed' && !isMobile ? 'symbol' : 'horizontal'}
            className={state === 'collapsed' && !isMobile ? 'w-7 shrink-0' : 'w-44'}
          />
          <span className='block text-[10px] font-semibold tracking-[0.18em] group-data-[collapsible=icon]:hidden'>
            {role === 'Super Admin' ? 'NETWORK CONTROL' : 'STORE WORKSPACE'}
          </span>
        </Link>
      </SidebarHeader>
      <SidebarContent aria-label='Workspaces'>
        {[
          { title: 'Workspace', ids: ['overview', 'tasks'] },
          { title: 'Operations', ids: ['orders', 'catalogue', 'inventory', 'team'] },
          { title: 'Business', ids: ['finance', 'support', 'reports'] },
          { title: 'Administration', ids: ['settings'] }
        ].map((group) => (
          <SidebarGroup key={group.title} className='px-2 py-2'>
            <SidebarGroupLabel className='text-[10px] uppercase tracking-widest text-white/65'>
              {group.title}
            </SidebarGroupLabel>
            <SidebarMenu className='gap-1'>
              {sections
                .filter((item) => group.ids.includes(item.id))
                .map((item) => {
                  const title =
                    item.id === 'overview' && role === 'Super Admin'
                      ? 'Network & home'
                      : item.title;
                  const Icon = Icons[item.icon];
                  const current = active === item.id;
                  return (
                    <SidebarMenuItem key={item.id}>
                      <SidebarMenuButton
                        render={
                          <Link
                            href={scoped(item.id)}
                            aria-label={title}
                            aria-current={current ? 'page' : undefined}
                            onClick={() => setOpenMobile(false)}
                          />
                        }
                        isActive={current}
                        tooltip={title}
                        className='min-h-10 rounded-lg px-3 data-active:bg-white/15 data-active:font-semibold data-active:text-white data-active:[box-shadow:inset_3px_0_0_var(--wc-accent)]'
                      >
                        <Icon />
                        <span>{title}</span>
                      </SidebarMenuButton>
                    </SidebarMenuItem>
                  );
                })}
            </SidebarMenu>
          </SidebarGroup>
        ))}
      </SidebarContent>
      <SidebarFooter className='border-t border-white/10 p-2'>
        <SidebarMenu>
          <SidebarMenuItem>
            <SidebarMenuButton
              render={<Link href={scoped('account')} aria-label='Account and about' />}
              tooltip='Account and about'
            >
              <Icons.account />
              <span>Account and about</span>
            </SidebarMenuButton>
          </SidebarMenuItem>
        </SidebarMenu>
      </SidebarFooter>
      <SidebarRail />
    </Sidebar>
  );
}

function WorkspaceHeader({
  stores,
  role,
  name,
  identity
}: {
  stores: Store[];
  role: 'Manager' | 'Super Admin';
  name: string;
  identity: string;
}) {
  const router = useRouter();
  const path = usePathname();
  const current = useSearchParams().get('store') ?? '';
  const store = stores.some((entry) => entry.id === current) ? current : (stores[0]?.id ?? '');
  const cache = useQueryClient();
  const [problem, setProblem] = useState(false);
  return (
    <header className='bg-card border-border flex min-h-16 shrink-0 flex-wrap items-center gap-3 border-b px-4 py-2 sm:px-6'>
      <SidebarTrigger aria-label='Toggle navigation' />
      <span className='hidden h-7 w-px bg-border sm:block' aria-hidden='true' />
      <label className='flex min-w-0 items-center gap-2 text-sm'>
        <span className='text-muted-foreground hidden sm:inline'>Store</span>
        <select
          aria-label='Active store'
          className='bg-background h-9 max-w-56 rounded-lg border px-3 font-medium'
          value={store}
          onChange={async (event) => {
            const next = event.target.value;
            await cache.cancelQueries();
            cache.clear();
            router.push(path + (next ? '?store=' + encodeURIComponent(next) : ''));
          }}
        >
          {stores.length === 0 && <option value=''>No assigned store</option>}
          {stores.map((entry) => (
            <option key={entry.id} value={entry.id}>
              {entry.name} · {entry.code}
              {entry.is_active ? '' : ' (inactive)'}
            </option>
          ))}
        </select>
      </label>
      {store && (
        <>
          <GlobalSearch
            key={identity + store + 'search'}
            identity={identity}
            store={store}
            role={role}
          />
          <OperationalAlerts key={identity + store + 'alerts'} identity={identity} store={store} />
        </>
      )}
      <div className='ml-auto flex flex-wrap items-center gap-2'>
        <ThemeModeToggle />
        <span className='hidden max-w-40 truncate text-sm font-semibold sm:inline'>{name}</span>
        <span className='bg-secondary text-secondary-foreground rounded-md px-2 py-1 text-xs font-medium'>
          {role}
        </span>
        <Button
          variant='ghost'
          type='button'
          onClick={async () => {
            setProblem(false);
            try {
              const response = await fetch('/api/admin/session', { method: 'DELETE' });
              if (!response.ok) throw new Error();
              cache.clear();
              window.location.replace('/login');
            } catch {
              setProblem(true);
            }
          }}
        >
          Sign out
        </Button>
      </div>
      {problem && (
        <p role='alert' className='text-destructive text-sm'>
          Sign-out failed. Try again.
        </p>
      )}
    </header>
  );
}
