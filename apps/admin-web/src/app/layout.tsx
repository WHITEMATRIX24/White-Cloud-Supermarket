import Providers from '@/components/layout/providers';
import { Toaster } from '@/components/ui/sonner';
import { DEFAULT_THEME } from '@/components/themes/theme.config';
import ThemeProvider from '@/components/themes/theme-provider';
import { brandThemeColor } from '@/lib/brand-metadata';
import type { Metadata, Viewport } from 'next';
import { headers } from 'next/headers';
import NextTopLoader from 'nextjs-toploader';
import { NuqsAdapter } from 'nuqs/adapters/next/app';
import '../styles/globals.css';

const appName = 'White Cloud Supermarket Admin';
const description = 'Administration workspace for White Cloud Supermarket.';
const appUrl = process.env.NEXT_PUBLIC_APP_URL;

export const metadata: Metadata = {
  ...(appUrl ? { metadataBase: new URL(appUrl) } : {}),
  title: { default: appName, template: '%s | ' + appName },
  description,
  openGraph: {
    title: appName,
    description,
    siteName: appName,
    type: 'website',
    ...(appUrl
      ? { images: [{ url: '/brand/full.png', width: 742, height: 527, alt: appName }] }
      : {})
  }
};

export const viewport: Viewport = {
  themeColor: brandThemeColor
};

export default async function RootLayout({ children }: { children: React.ReactNode }) {
  const nonce = (await headers()).get('x-nonce') ?? undefined;
  return (
    <html lang='en' suppressHydrationWarning data-theme={DEFAULT_THEME}>
      <body className='bg-background overflow-x-hidden overscroll-none font-sans antialiased'>
        <NextTopLoader color='var(--primary)' showSpinner={false} />
        <NuqsAdapter>
          <ThemeProvider
            attribute='class'
            defaultTheme='light'
            enableSystem
            disableTransitionOnChange
            enableColorScheme
            nonce={nonce}
          >
            <Providers activeThemeValue={DEFAULT_THEME}>
              <Toaster />
              {children}
            </Providers>
          </ThemeProvider>
        </NuqsAdapter>
      </body>
    </html>
  );
}
