import ResultsClient from './results-client';

export const metadata = { title: 'Battle results — Showup' };

export default async function ResultsPage({ params }) {
  const { code } = await params;
  return <ResultsClient code={code} />;
}
