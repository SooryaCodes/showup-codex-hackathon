import '../styles.css';
import { GeistSans } from 'geist/font/sans';

export const metadata = {
  title: 'Showup — Rep Royale',
  description: 'Show up. Snap. Get your Day Card.',
  applicationName: 'Showup',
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
      <body>{children}</body>
    </html>
  );
}
