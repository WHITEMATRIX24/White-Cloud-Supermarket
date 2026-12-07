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
    <SidebarProvider defaultOpen={open} className='h-dvh'>
      <a
        href='#main-content'
        className='bg-background sr-only rounded p-2 focus:not-sr-only focus:absolute focus:z-50'
      >
        Skip to content
      </a>
      <Navigation role={role} />
      <SidebarInset id='main-content' className='min-w-0 overflow-hidden'>
        <WorkspaceHeader name={name} role={role} stores={stores} />
        <div className='bg-muted/25 flex min-h-0 flex-1 flex-col overflow-y-auto'>{children}</div>
      </SidebarInset>
    </SidebarProvider>
  );
}

function Navigation({ role }: { role: 'Manager' | 'Super Admin' }) {
  const { state, isMobile, setOpenMobile } = useSidebar();
  const path = usePathname();
  const store = useSearchParams().get('store');
  const links = Object.entries(workspaces);
  const groups = [
    {
      label: 'Operations',
      links: [
        ['overview', { title: 'Overview' }],
        ['reports', { title: 'Operational reports' }],
        ...links.filter(([, view]) => !view.global)
      ] as const
    },
    { label: 'Platform administration', links: links.filter(([, view]) => view.global) }
  ];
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
      <SidebarHeader className='px-3 py-4 group-data-[collapsible=icon]:px-1'>
        <Link href={scoped('overview')} aria-label='White Cloud Admin overview'>
          <BrandMark
            decorative
            variant={state === 'collapsed' && !isMobile ? 'symbol' : 'horizontal'}
            className='w-44'
          />
        </Link>
      </SidebarHeader>
      <SidebarContent>
        {groups
          .filter((_, index) => index === 0 || role === 'Super Admin')
          .map((group) => (
            <SidebarGroup key={group.label}>
              <SidebarGroupLabel>{group.label}</SidebarGroupLabel>
              <SidebarMenu>
                {group.links.map(([id, view]) => {
                  const Icon = Icons[icons[id] ?? 'page'];
                  const current = path === '/dashboard/' + id;
                  return (
                    <SidebarMenuItem key={id}>
                      <SidebarMenuButton
                        render={
                          <Link
                            href={scoped(id)}
                            aria-label={view.title}
                            aria-current={current ? 'page' : undefined}
                            onClick={() => setOpenMobile(false)}
                          />
                        }
                        isActive={current}
                        tooltip={view.title}
                      >
                        <Icon />
                        <span>{view.title}</span>
                      </SidebarMenuButton>
                    </SidebarMenuItem>
                  );
                })}
              </SidebarMenu>
            </SidebarGroup>
          ))}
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
