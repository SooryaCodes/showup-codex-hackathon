import JoinBattleClient from './join-client';

export const metadata = { title: 'Join a battle — Showup' };

export default async function JoinBattlePage({ params }) {
  const { code } = await params;
  return <JoinBattleClient code={code} />;
}
