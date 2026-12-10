import '../styles.css';
import { GeistSans } from 'geist/font/sans';
import AppSidebar from '../components/AppSidebar';

export const metadata = {
  title: 'Showup',
  description: 'Show up. Snap. Get your Day Card.',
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
