import LiveBattleClient from './live-client';

export const metadata = { title: 'Live battle — Showup' };

export default async function LiveBattlePage({ params }) {
  const { code } = await params;
  return <LiveBattleClient code={code} />;
}
