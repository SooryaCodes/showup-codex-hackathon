import CountdownClient from './countdown-client';

export const metadata = { title: 'Battle countdown — Showup' };

export default async function CountdownPage({ params }) {
  const { code } = await params;
  return <CountdownClient code={code} />;
}
