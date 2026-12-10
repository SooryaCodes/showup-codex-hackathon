import BattleLobbyClient from './lobby-client';

export const metadata = { title: 'Battle lobby — Showup' };

export default async function BattleLobbyPage({ params }) {
  const { code } = await params;
  return <BattleLobbyClient code={code} />;
}
