// Neutral placeholders until the signed-in user's real numbers load.
export const DAYCARD_STATS = [
  { id: 'workout', label: 'Workout', value: 'Workout' },
  { id: 'time', label: 'Time', value: '—' },
  { id: 'lift', label: 'Top lift', value: '—' },
  { id: 'reps', label: 'Reps counted', value: '0' },
  { id: 'streak', label: 'Streak', value: '—' },
  { id: 'crew', label: 'Crew', value: 'Solo' },
  { id: 'protein', label: 'Protein', value: '—' },
  { id: 'date', label: 'Date', value: '—' },
  { id: 'battle', label: 'Battle', value: '—' },
];

export const DAYCARD_LAYOUTS = [
  { id: 'stats', name: 'Stats', detail: 'Six stats, one clean frame', kind: 'Free' },
  { id: 'big', name: 'Big number', detail: 'Your streak takes the lead', kind: 'Free' },
  { id: 'framed', name: 'Framed', detail: 'Photo first, stats below', kind: 'Free' },
  { id: 'minimal', name: 'Minimal', detail: 'One small corner tag', kind: 'Free' },
  { id: 'swiss', name: 'Swiss', detail: 'A bold poster for your streak', kind: 'Pro' },
  { id: 'type', name: 'Type', detail: 'Show up. Make it count.', kind: 'Pro' },
  { id: 'split', name: 'Side by side', detail: 'Photo with your stats next to it', kind: 'Pro' },
];

export const DAYCARD_CAPTIONS = {
  Hype: 'Showed up today. Not stopping now.',
  Funny: 'Chose the gym over my bed. Bed is furious.',
  Savage: 'Showed up again. Your move.',
};
