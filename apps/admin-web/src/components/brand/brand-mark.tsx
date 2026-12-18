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
  transparent = false,
  lightSurface = false,
  className
}: {
  variant?: keyof typeof artwork;
  decorative?: boolean;
  transparent?: boolean;
  lightSurface?: boolean;
  className?: string;
}) {
  const onLight = lightSurface && variant === 'horizontal';
  const suffix = onLight ? '-light-surface' : transparent && variant !== 'full' ? '-transparent' : '';
  const mark = (file: string, extra?: string) => (
    <Image
      alt={decorative ? '' : 'White Cloud Supermarket'}
      src={'/brand/' + variant + file + '.png'}
      {...artwork[variant]}
      className={cn('h-auto max-w-full', !transparent && !onLight && 'rounded-sm', className, extra)}
      unoptimized
    />
  );
  return onLight ? (
    <>
      {mark('-light-surface', 'dark:hidden')}
      {mark('-transparent', 'hidden dark:block')}
    </>
  ) : mark(suffix);
}
