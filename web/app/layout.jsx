import '../styles.css';
import { GeistSans } from 'geist/font/sans';
import AppSidebar from '../components/AppSidebar';

export const metadata = {
  metadataBase: new URL('https://showup.zevora.io'),
  title: 'Showup — just show up',
  description: 'Daily photo check-ins, streaks and a crew that notices when you skip. Live rep battles, meals from a photo, an AI coach and your transformation reel. On iPhone and at showup.zevora.io.',
  openGraph: { title: 'Showup — just show up', description: 'Daily check-ins, streaks and a crew that notices.', url: 'https://showup.zevora.io', siteName: 'Showup', images: [{ url: '/landing/og.png', width: 1200, height: 630 }], type: 'website' },
  twitter: { card: 'summary_large_image', title: 'Showup — just show up', description: 'Daily check-ins, streaks and a crew that notices.', images: ['/landing/og.png'] },
  applicationName: 'Showup',
  manifest: '/manifest.webmanifest',
  icons: { icon: '/icon-192.png', apple: '/apple-touch-icon.png' },
  appleWebApp: { capable: true, title: 'Showup', statusBarStyle: 'default' },
};

export const viewport = {
  width: 'device-width',
  initialScale: 1,
  viewportFit: 'cover',
  themeColor: '#ffffff',
};

export default function RootLayout({ children }) {
  return (
    <html lang="en" className={GeistSans.variable}>
      <body><div className="app-frame"><AppSidebar /><div className="app-main">{children}</div></div></body>
    </html>
  );
}
