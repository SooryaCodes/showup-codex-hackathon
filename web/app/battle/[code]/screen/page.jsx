import BattleScreenClient from './screen-client';

export const metadata = { title: 'Rep Royale — big-screen judge view' };

export default async function BattleScreenPage({ params }) {
  const { code } = await params;
  return <BattleScreenClient code={code} />;
}
