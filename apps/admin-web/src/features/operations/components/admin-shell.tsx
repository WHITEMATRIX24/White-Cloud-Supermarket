'use client';

import { BrandMark } from '@/components/brand/brand-mark';
import { Icons } from '@/components/icons';
import { Button } from '@/components/ui/button';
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
import { workspaces } from '@/features/operations/api/workspaces';
import type { Store } from '@/features/operations/api/session';
import Link from 'next/link';
import { usePathname, useRouter, useSearchParams } from 'next/navigation';
import { useQueryClient } from '@tanstack/react-query';
import { useState, type ReactNode } from 'react';
import { IconChevronDown } from '@tabler/icons-react';

export function AdminShell({
  children,
  name,
  role,
  stores,
  open
}: {
  children: ReactNode;
  name: string;
  role: 'Manager' | 'Super Admin';
  stores: Store[];
  open: boolean;
}) {
  return (
    <SidebarProvider
      defaultOpen={open}
      className='h-dvh [--sidebar:#252865] [--sidebar-accent:#4e4a9f] [--sidebar-accent-foreground:#fff] [--sidebar-foreground:#f5f3ff] [--sidebar-ring:#89e9e3]'
    >
      <a
        href='#main-content'
        className='bg-background sr-only rounded p-2 focus:not-sr-only focus:absolute focus:z-50'
      >
        Skip to content
      </a>
      <Navigation role={role} />
      <SidebarInset id='main-content' className='min-w-0 overflow-hidden'>
        <WorkspaceHeader name={name} role={role} stores={stores} />
        <div className='flex min-h-0 flex-1 flex-col overflow-y-auto bg-[linear-gradient(145deg,#f9f8ff,#efedfa)] text-[#191742] dark:bg-none dark:bg-background dark:text-foreground'>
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
  const groups = [
    { label: 'Overview', links: ['overview'] },
    { label: 'Commerce', links: ['orders', 'support'] },
    { label: 'Catalogue and inventory', links: ['catalogue', 'inventory'] },
    { label: 'Fulfilment and delivery', links: ['fulfilment', 'delivery'] },
    { label: 'Finance', links: ['finance', 'reconciliation', 'tax'] },
    { label: 'Reports and audit', links: ['reports', 'history', 'audit'] },
    { label: 'Administration', links: ['planning', 'notifications', 'platform', 'staff'] }
  ];
  const specialTitles: Record<string, string> = {
    overview: 'Overview',
    reports: 'Operational reports'
  };
  const icons: Record<string, keyof typeof Icons> = {
    overview: 'dashboard',
    reports: 'post',
    orders: 'post',
    catalogue: 'product',
    inventory: 'workspace',
    fulfilment: 'forms',
    delivery: 'calendar',
    support: 'chat',
    finance: 'billing',
    reconciliation: 'billing',
    planning: 'calendar',
    notifications: 'notification',
    platform: 'adjustments',
    staff: 'teams',
    tax: 'post',
    audit: 'lock'
  };
  const scoped = (id: string) =>
    '/dashboard/' + id + (store ? '?store=' + encodeURIComponent(store) : '');
  return (
    <Sidebar collapsible='icon' variant='inset'>
      <SidebarHeader className='px-4 py-5 group-data-[collapsible=icon]:px-1'>
        <Link href={scoped('overview')} aria-label='White Cloud Admin overview'>
          <BrandMark
            decorative
            variant={state === 'collapsed' && !isMobile ? 'symbol' : 'horizontal'}
            className='w-44'
          />
          <span className='mt-2 block pl-1 text-[10px] font-semibold tracking-[0.18em] group-data-[collapsible=icon]:hidden'>
            CLOUD SUPERMARKET
          </span>
        </Link>
      </SidebarHeader>
      <SidebarContent aria-label='Workspaces'>
        {groups.map((group) => {
          const visible = group.links.filter(
            (id) => !workspaces[id]?.global || role === 'Super Admin'
          );
          if (!visible.length) return null;
          return (
            <SidebarGroup key={group.label}>
              <details key={state} open className='group/workspace min-w-0'>
                <SidebarGroupLabel
                  render={<summary aria-label={group.label} />}
                  className='cursor-pointer list-none justify-between text-[10px] font-semibold tracking-wide text-[#e4e0ff] uppercase group-data-[collapsible=icon]:hidden [&::-webkit-details-marker]:hidden'
                >
                  {group.label}
                  <IconChevronDown
                    className='size-3 -rotate-90 group-open/workspace:rotate-0'
                    aria-hidden='true'
                  />
                </SidebarGroupLabel>
                <SidebarMenu>
                  {visible.map((id) => {
                    const title = workspaces[id]?.title ?? specialTitles[id];
                    const Icon = Icons[icons[id] ?? 'page'];
                    const current = path === '/dashboard/' + id;
                    return (
                      <SidebarMenuItem key={id}>
                        <SidebarMenuButton
                          render={
                            <Link
                              href={scoped(id)}
                              aria-label={title}
                              aria-current={current ? 'page' : undefined}
                              onClick={() => setOpenMobile(false)}
                            />
                          }
                          isActive={current}
                          tooltip={title}
                          className='h-9 data-active:bg-[linear-gradient(110deg,#524cb7,#7771ce)]'
                        >
                          <Icon />
                          <span>{title}</span>
                        </SidebarMenuButton>
                      </SidebarMenuItem>
                    );
                  })}
                </SidebarMenu>
              </details>
            </SidebarGroup>
          );
        })}
      </SidebarContent>
      <SidebarFooter>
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

function WorkspaceHeader({ stores, role, name }: { stores: Store[]; role: string; name: string }) {
  const router = useRouter();
  const path = usePathname();
  const current = useSearchParams().get('store') ?? '';
  const store = stores.some((entry) => entry.id === current) ? current : (stores[0]?.id ?? '');
  const cache = useQueryClient();
  const [problem, setProblem] = useState(false);
  return (
    <header className='bg-card border-border flex min-h-16 flex-wrap items-center gap-3 border-b px-3 py-2 sm:px-6'>
      <SidebarTrigger />
      <label className='flex min-w-0 items-center gap-2 text-sm'>
        <span className='text-muted-foreground hidden sm:inline'>Store</span>
        <select
          aria-label='Active store'
          className='bg-background h-9 max-w-52 rounded-md border px-2'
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
        <form
          role='search'
          className='relative ml-auto hidden min-w-0 max-w-sm flex-1 lg:block'
          onSubmit={(event) => {
            event.preventDefault();
            const query = String(new FormData(event.currentTarget).get('reference') ?? '').trim();
            const params = new URLSearchParams({ store });
            if (query.length >= 2) params.set('q', query);
            router.push('/dashboard/orders?' + params);
          }}
        >
          <Icons.search
            className='text-muted-foreground pointer-events-none absolute top-2.5 left-3 size-4'
            aria-hidden='true'
          />
          <input
            aria-label='Search orders by reference'
            name='reference'
            placeholder='Search by order reference'
            maxLength={48}
            className='bg-background text-foreground focus-visible:ring-ring h-9 w-full rounded-xl border py-1 pr-2 pl-9 text-sm focus-visible:ring-2'
          />
        </form>
      )}
      <div className='ml-auto flex flex-wrap items-center gap-2'>
        <span className='text-muted-foreground hidden text-sm sm:inline'>{name}</span>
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
