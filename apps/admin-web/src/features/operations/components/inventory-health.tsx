'use client';
import { DecisionNote } from './decision-note';

import { useState } from 'react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { Icons } from '@/components/icons';
import { Button } from '@/components/ui/button';
import { cn } from '@/lib/utils';
import { GatewayError, operationsRequest, operationUrl } from '../api/service';
import { explain, type Finding } from './inventory-health-copy';

const base = '/v1/manager/stores/{store_id}/inventory';
const runPath = base + '/reconciliation';
const reviewPath = base + '/exceptions/{exception_id}/acknowledge';
const sections = {
  open: 'All open',
  critical: 'Critical',
  attention: 'Needs attention',
  reviewed: 'Reviewed',
  resolved: 'Resolved',
  checks: 'Previous stock checks'
};
type Section = keyof typeof sections;
type Issue = Finding & {
  id: string;
  critical: boolean;
  last_seen_at: string;
  acknowledged_at: string | null;
  acknowledgement: string | null;
  resolved_at: string | null;
};
type Check = { id: string; created_at: string; issue_count: number; actor_id: string | null };
type Health = {
  unaffected_skus: number;
  critical: number;
  attention: number;
  reviewed: number;
  items: Issue[];
  checks: Check[];
  latest: Check | null;
  has_more: boolean;
};
type Scope = { store: string; identity: string };
const date = (value: string) =>
  new Date(value).toLocaleString('en-IN', { dateStyle: 'medium', timeStyle: 'short' });
const result = (n: number) =>
  n === 0 ? 'No problems found' : n === 1 ? '1 problem found' : n + ' problems found';

function FindingDetails({ item }: { item: Finding }) {
  const { step, differences } = explain(item);
  return (
    <div className='grid min-w-0 gap-2 text-sm'>
      {differences.length > 0 && (
        <ul className='rounded-lg bg-muted/60 px-3 py-2 tabular-nums'>
          {differences.map((difference, i) => (
            <li key={i}>{difference}</li>
          ))}
        </ul>
      )}
      <p>
        <strong>Next step</strong> · {step}
      </p>
      <details className='text-muted-foreground'>
        <summary className='cursor-pointer py-1 text-xs'>Technical details</summary>
        <pre className='max-h-52 overflow-auto rounded-md bg-muted p-3 text-xs whitespace-pre-wrap break-all'>
          {JSON.stringify(item, null, 2)}
        </pre>
      </details>
    </div>
  );
}

function CheckReport({ store, identity, id }: Scope & { id: string }) {
  const report = useQuery({
    queryKey: ['operations', identity, store, 'inventory-check', id],
    queryFn: ({ signal }) =>
      operationsRequest(operationUrl(runPath + '/{run_id}', store, { run_id: id }), {
        signal
      }) as Promise<Check & { findings: Finding[] }>
  });
  if (report.isError)
    return (
      <Button variant='outline' onClick={() => void report.refetch()}>
        Retry loading report
      </Button>
    );
  if (!report.data) return <p role='status'>Loading stock check…</p>;
  const data = report.data;
  return (
    <div className='grid min-w-0 gap-3 border-t p-4 text-sm'>
      <p>
        {date(data.created_at)} · {result(data.issue_count)}. These findings reflect the time of the
        check.
      </p>
      {data.findings.map((finding, i) => (
        <details key={i} className='min-w-0'>
          <summary className='cursor-pointer py-2 font-medium'>
            {[
              finding.product_name,
              finding.batch_no && 'Batch ' + finding.batch_no,
              explain(finding).title
            ]
              .filter(Boolean)
              .join(' · ')}
          </summary>
          <FindingDetails item={finding} />
        </details>
      ))}
    </div>
  );
}

function IssueCard({
  issue,
  store,
  allowReview,
  expanded
}: {
  issue: Issue;
  store: string;
  allowReview: boolean;
  expanded: boolean;
}) {
  const cache = useQueryClient();
  const [open, setOpen] = useState(expanded);
  const [reason, setReason] = useState('');
  const [busy, setBusy] = useState(false);
  const [key, setKey] = useState('');
  const [error, setError] = useState('');
  const [sent, setSent] = useState(false);
  const resolved = !!issue.resolved_at;
  const reviewed = !!issue.acknowledged_at || sent;
  const { title, differences } = explain(issue);
  async function review() {
    if (busy || resolved || reviewed) return;
    const request = key || crypto.randomUUID();
    setKey(request);
    setBusy(true);
    setError('');
    try {
      await operationsRequest(operationUrl(reviewPath, store, { exception_id: issue.id }), {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'Idempotency-Key': request },
        body: JSON.stringify({ reason: reason.trim() || 'Inventory alert reviewed' })
      });
      setSent(true);
      await cache.invalidateQueries({ queryKey: ['operations'] });
    } catch (e) {
      if (e instanceof GatewayError && e.status < 500) {
        setKey('');
        setError(
          e.status === 409
            ? 'This issue has already been reviewed or resolved.'
            : 'Could not save your note. Check your access and try again.'
        );
        if (e.status === 409) void cache.invalidateQueries({ queryKey: ['operations'] });
      } else setError('Review not confirmed. Retry to check the same request.');
    } finally {
      setBusy(false);
    }
  }
  return (
    <article className='grid min-w-0 gap-3 p-4 sm:p-5'>
      <div className='flex flex-wrap items-center gap-3'>
        <div className='min-w-0 flex-1 basis-56 break-words'>
          <div className='mb-1 flex flex-wrap items-center gap-2 text-xs'>
            <span
              className={cn(
                'rounded-md px-2 py-1 font-medium',
                resolved
                  ? 'bg-muted'
                  : issue.critical
                    ? 'bg-destructive/10 text-destructive'
                    : 'bg-warning/15 text-foreground'
              )}
            >
              {resolved ? 'Resolved' : issue.critical ? 'Critical' : 'Needs attention'}
            </span>
            {reviewed && !resolved && <span>Reviewed · still open</span>}
            <span className='text-muted-foreground'>
              {resolved ? 'Resolved ' : 'Last seen '}
              {date(issue.resolved_at ?? issue.last_seen_at)}
            </span>
          </div>
          <h3 className='font-semibold'>
            {issue.product_name || title}
            {issue.batch_no && (
              <span className='font-normal text-muted-foreground'> · Batch {issue.batch_no}</span>
            )}
          </h3>
          {issue.product_name && <p className='text-sm'>{title}</p>}
          {!open && differences.length > 0 && (
            <p className='mt-1 text-sm text-muted-foreground'>{differences[0]}</p>
          )}
        </div>
        <Button variant='outline' aria-expanded={open} onClick={() => setOpen(!open)}>
          {open ? 'Close' : reviewed || resolved ? 'View details' : 'Review'}
        </Button>
      </div>
      {open && (
        <div className='grid min-w-0 gap-3 border-t pt-3'>
          <FindingDetails item={issue} />
          {issue.acknowledgement && (
            <p className='text-sm break-words'>Review note · {issue.acknowledgement}</p>
          )}
          {sent && <p role='status'>Review recorded.</p>}
          {!reviewed && !resolved && allowReview && (
            <>
              <DecisionNote value={reason} onChange={setReason} disabled={!!key} />
              <div className='flex flex-wrap items-center gap-3'>
                <Button disabled={busy} onClick={review}>
                  {busy ? 'Saving…' : key ? 'Retry review' : 'Mark as reviewed'}
                </Button>
                <p className='text-xs text-muted-foreground'>
                  The issue stays open. Stock and safety holds stay unchanged.
                </p>
              </div>
              {error && <p role='alert'>{error}</p>}
            </>
          )}
        </div>
      )}
    </article>
  );
}

export function InventoryHealth({
  store,
  identity,
  actions,
  history,
  record
}: Scope & { actions: string[]; history: boolean; record?: string }) {
  const cache = useQueryClient();
  const [section, setSection] = useState<Section>(history ? 'checks' : 'open');
  const [offset, setOffset] = useState(0);
  const [pinned, setPinned] = useState(history ? undefined : record);
  const [report, setReport] = useState(history ? record : undefined);
  const [pending, setPending] = useState('');
  const [running, setRunning] = useState(false);
  const [notice, setNotice] = useState('');
  const limit = 20;
  const query = useQuery({
    queryKey: ['operations', identity, store, 'health', section, offset, pinned],
    queryFn: ({ signal }) =>
      operationsRequest(
        operationUrl(base + '/health', store, {
          section,
          offset: String(offset),
          limit: String(limit),
          ...(pinned ? { exception_id: pinned } : {})
        }),
        { signal }
      ) as Promise<Health>,
    refetchInterval: 60000
  });
  function select(next: Section) {
    setSection(next);
    setOffset(0);
    setPinned(undefined);
    setReport(undefined);
  }
  async function run() {
    if (running) return;
    const key = pending || crypto.randomUUID();
    setPending(key);
    setRunning(true);
    setNotice('');
    try {
      const check = (await operationsRequest(operationUrl(runPath, store), {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'Idempotency-Key': key },
        body: '{}'
      })) as Check;
      setPending('');
      setNotice('Stock check complete. ' + result(check.issue_count) + '.');
      select('open');
      await Promise.all(
        ['operations', 'overview'].map((name) => cache.invalidateQueries({ queryKey: [name] }))
      );
    } catch (e) {
      if (e instanceof GatewayError && e.status < 500) {
        setPending('');
        setNotice('Could not run the check. Verify your store access and try again.');
      } else setNotice('Check not confirmed. Retry to retrieve the same result.');
    } finally {
      setRunning(false);
    }
  }
  const data = query.data;
  return (
    <section aria-label='Stock health dashboard' className='grid min-w-0 gap-4'>
      <div className='flex flex-wrap items-center justify-between gap-3'>
        <p className='text-sm text-muted-foreground'>
          {data &&
            (data.latest
              ? 'Last checked ' + date(data.latest.created_at)
              : 'No stock checks recorded yet')}
        </p>
        {actions.includes(runPath) && (
          <Button onClick={run} disabled={running}>
            <Icons.checks className='size-4' />
            {running ? 'Checking stock…' : pending ? 'Retry stock check' : 'Run stock check'}
          </Button>
        )}
      </div>
      {notice && (
        <p role='status' className='rounded-lg bg-muted p-3 text-sm'>
          {notice}
        </p>
      )}
      {query.isError && (
        <div role='alert'>
          Could not refresh inventory health.{' '}
          <Button variant='outline' onClick={() => void query.refetch()}>
            Retry
          </Button>
        </div>
      )}
      {!data && !query.isError && <p role='status'>Loading stock records…</p>}
      {data && (
        <>
          <div className='grid gap-3 sm:grid-cols-3'>
            {[
              {
                icon: Icons.circleCheck,
                label: 'Products without open issues',
                value: data.unaffected_skus,
                color: 'text-success'
              },
              {
                icon: Icons.warning,
                label: 'Needs attention',
                value: data.attention,
                color: 'text-warning'
              },
              {
                icon: Icons.alertCircle,
                label: 'Critical issues',
                value: data.critical,
                color: 'text-destructive'
              }
            ].map(({ icon: Icon, label, value, color }) => (
              <div key={label} className='flex items-center gap-3 rounded-xl border bg-card p-4'>
                <Icon className={cn('size-6 shrink-0', color)} aria-hidden='true' />
                <div>
                  <p className='text-2xl font-semibold tabular-nums'>
                    {value.toLocaleString('en-IN')}
                  </p>
                  <p className='text-sm text-muted-foreground'>{label}</p>
                </div>
              </div>
            ))}
          </div>
          <div className='min-w-0 rounded-xl border bg-card'>
            <nav aria-label='Stock issues and checks' className='flex flex-wrap gap-1 border-b p-2'>
              {(Object.keys(sections) as Section[]).map((key) => (
                <Button
                  key={key}
                  variant={section === key && !pinned ? 'secondary' : 'ghost'}
                  aria-pressed={section === key && !pinned}
                  size='sm'
                  onClick={() => select(key)}
                >
                  {sections[key]}
                  {key === 'reviewed' ? ' (' + data.reviewed + ')' : ''}
                </Button>
              ))}
            </nav>
            {pinned && (
              <Button variant='link' onClick={() => select('open')}>
                Show all open issues
              </Button>
            )}
            {section === 'checks' ? (
              <div className='divide-y'>
                {report && !data.checks.some((check) => check.id === report) && (
                  <CheckReport store={store} identity={identity} id={report} />
                )}
                {data.checks.map((check) => (
                  <div key={check.id}>
                    <div className='flex flex-wrap items-center justify-between gap-3 p-4'>
                      <div>
                        <p className='font-medium'>{result(check.issue_count)}</p>
                        <p className='text-sm text-muted-foreground'>
                          {date(check.created_at)} · {check.actor_id ? 'Manual' : 'Automatic'}
                        </p>
                      </div>
                      <Button
                        variant='outline'
                        aria-expanded={report === check.id}
                        onClick={() => setReport(report === check.id ? undefined : check.id)}
                      >
                        {report === check.id ? 'Close report' : 'View report'}
                      </Button>
                    </div>
                    {report === check.id && (
                      <CheckReport store={store} identity={identity} id={check.id} />
                    )}
                  </div>
                ))}
                {!data.checks.length && <p className='p-5'>No checks on this page.</p>}
              </div>
            ) : (
              <div className='divide-y'>
                {data.items.map((issue) => (
                  <IssueCard
                    key={issue.id}
                    store={store}
                    issue={issue}
                    expanded={!!pinned}
                    allowReview={actions.includes(reviewPath)}
                  />
                ))}
                {!data.items.length && (
                  <p className='p-6 text-center text-sm text-muted-foreground'>
                    {pinned
                      ? 'Issue unavailable for this store.'
                      : offset
                        ? 'No more issues.'
                        : section === 'open'
                          ? 'No open issues recorded.'
                          : 'No issues in this group.'}
                  </p>
                )}
              </div>
            )}
            {(offset > 0 || data.has_more) && (
              <div className='flex items-center justify-between border-t p-3'>
                <Button
                  variant='outline'
                  disabled={!offset}
                  onClick={() => {
                    setOffset(offset - limit);
                    setReport(undefined);
                  }}
                >
                  Previous
                </Button>
                <span className='text-sm'>Page {1 + offset / limit}</span>
                <Button
                  variant='outline'
                  disabled={!data.has_more}
                  onClick={() => {
                    setOffset(offset + limit);
                    setReport(undefined);
                  }}
                >
                  Next
                </Button>
              </div>
            )}
          </div>
        </>
      )}
    </section>
  );
}
