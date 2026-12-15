import { Badge } from '@/components/ui/badge';
import { formatValue } from '@/features/operations/api/service';
import { cn } from '@/lib/utils';

const positive = new Set([
  'APPROVED',
  'ACTIVE',
  'LIVE',
  'DELIVERED',
  'PAID',
  'MATCHED',
  'RESOLVED',
  'COMPLETED',
  'PUBLISHED',
  'RELEASED',
  'SUCCESS',
  'CAPTURED',
  'PACKED'
]);
const caution = new Set([
  'PENDING',
  'AWAITING_REVIEW',
  'UNDER_REVIEW',
  'WAITING_CUSTOMER',
  'RESOLUTION_PROPOSED',
  'NEAR_EXPIRY',
  'SHORT_SHELF_LIFE',
  'QUARANTINED',
  'BLOCKED',
  'HELD',
  'VARIANCE'
]);
const danger = new Set([
  'REJECTED',
  'FAILED',
  'DELIVERY_FAILED',
  'EXPIRED',
  'EXPIRY',
  'CANCELLED',
  'DEAD',
  'ERROR'
]);
const progress = new Set([
  'CONFIRMED',
  'ASSIGNED',
  'PICKING',
  'COLLECTED',
  'DISPATCHED',
  'IN_PROGRESS',
  'RECEIVED',
  'OPEN',
  'QUEUED'
]);

export function statusTone(value: string) {
  if (positive.has(value)) return 'success';
  if (caution.has(value)) return 'warning';
  if (danger.has(value)) return 'destructive';
  if (progress.has(value)) return 'info';
  return 'neutral';
}
export function StatusBadge({ value, field = 'status' }: { value: string; field?: string }) {
  const tone = statusTone(value);
  return (
    <Badge
      variant='outline'
      className={cn(
        'h-auto min-h-6 max-w-full gap-1.5 whitespace-normal rounded-md border-transparent px-2 py-1 text-left leading-tight',
        {
          'bg-success/10 text-success': tone === 'success',
          'bg-warning/10 text-warning': tone === 'warning',
          'bg-destructive/10 text-destructive': tone === 'destructive',
          'bg-info/10 text-info': tone === 'info',
          'bg-muted text-muted-foreground': tone === 'neutral'
        }
      )}
    >
      <span aria-hidden='true' className='size-1.5 shrink-0 rounded-full bg-current' />
      {formatValue(field, value)}
    </Badge>
  );
}
