import Image from 'next/image';
import { cn } from '@/lib/utils';

const artwork = {
  full: { width: 742, height: 527 },
  horizontal: { width: 485, height: 103 },
  symbol: { width: 141, height: 91 }
};

export function BrandMark({
  variant = 'full',
  decorative = false,
  className
}: {
  variant?: keyof typeof artwork;
  decorative?: boolean;
  className?: string;
}) {
  return (
    <Image
      alt={decorative ? '' : 'White Cloud Supermarket'}
      src={'/brand/' + variant + '.png'}
      {...artwork[variant]}
      className={cn('h-auto max-w-full rounded-sm', className)}
      unoptimized
    />
  );
}
