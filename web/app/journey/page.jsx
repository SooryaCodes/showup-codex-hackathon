'use client';

import { useEffect, useMemo, useState } from 'react';
import dynamic from 'next/dynamic';
import {
  ArrowLeft, ArrowRight, CalendarDays, Camera, Check, ChevronRight,
  Images, Play, Scale, Sparkles, Utensils, X,
} from 'lucide-react';

const TransformationReel = dynamic(() => import('../../components/TransformationReel'), { ssr: false });
import styles from './journey.module.css';
import { dateFromKey, dateKey, getStreakLength, loadJourneyData, summarizeMacros } from '../../lib/journey';

const dateLabel = (key, options = { weekday: 'short', month: 'short', day: 'numeric' }) =>
  new Intl.DateTimeFormat(undefined, options).format(dateFromKey(key));

function Photo({ src, alt, className = '', label = 'No photo yet' }) {
  const [failed, setFailed] = useState(false);
  if (!src || failed) {
    return <div className={`${styles.photoFallback} ${className}`}><Camera size={19} /><span>{failed ? 'Photo unavailable' : label}</span></div>;
  }
  return <img className={className} src={src} alt={alt} onError={() => setFailed(true)} />;
}

function TopBar({ active }) {
  return <header className={styles.topbar}>
    <a href="/" className={styles.brand} aria-label="Showup home"><img src="/brand/showup-mark.png" alt="" width="28" height="28" style={{ borderRadius: 8 }} /><span>showup</span></a>
    <nav className={styles.topNav} aria-label="Your progress">
      <a href="/journey" aria-current={active === 'journey' ? 'page' : undefined}>Journey</a>
      <a href="/meals" aria-current={active === 'meals' ? 'page' : undefined}>Meals</a>
    </nav>
  </header>;
}

function LoadState({ status, error, retry }) {
  if (status === 'loading') return <div className={styles.loadState} role="status">Loading your days…</div>;
  if (status === 'unavailable') return <EmptyState title="Connect your account" body="Journey photos sync from your Showup account. Check the connection, then open this page again." />;
  if (status === 'signed_out') return <EmptyState title="Your days are waiting here" body="Sign in to see your check-ins, photos, workouts, meals and progress in one place." action="Return to Showup" href="/" />;
  if (status === 'error') return <EmptyState title="We couldn't load your journey" body={error || 'Check your connection and try again.'} action="Try again" onClick={retry} />;
  return null;
}

function EmptyState({ title, body, action, href, onClick }) {
  return <section className={styles.emptyState}>
    <span className={styles.emptyMark}><Images size={21} /></span>
    <h2>{title}</h2><p>{body}</p>
    {action && (href ? <a className={styles.darkButton} href={href}>{action}<ArrowRight size={16} /></a> : <button className={styles.darkButton} type="button" onClick={onClick}>{action}<ArrowRight size={16} /></button>)}
  </section>;
}

function WeightChart({ days }) {
  const weights = days.filter((day) => Number(day.checkin?.weight_kg) > 0).map((day) => ({ date: day.date, weight: Number(day.checkin.weight_kg) }));
  if (!weights.length) return <div className={styles.chartEmpty}>Your check-in weights will be plotted here.</div>;

  const min = Math.min(...weights.map((point) => point.weight));
  const max = Math.max(...weights.map((point) => point.weight));
  const range = Math.max(max - min, 1);
  const points = weights.map((point, index) => {
    const x = weights.length === 1 ? 50 : 5 + (index / (weights.length - 1)) * 90;
    const y = 88 - ((point.weight - min) / range) * 68;
    return { ...point, x, y };
  });
  const path = points.map((point, index) => `${index ? 'L' : 'M'} ${point.x} ${point.y}`).join(' ');
  const change = weights.length > 1 ? weights[weights.length - 1].weight - weights[0].weight : 0;
  return <>
    <div className={styles.chartLead}><strong>{weights[weights.length - 1].weight.toFixed(1)} <small>kg</small></strong><span>{weights.length > 1 ? `${change > 0 ? '+' : ''}${change.toFixed(1)} kg since first check-in` : 'First weight saved'}</span></div>
    <svg className={styles.weightSvg} viewBox="0 0 100 100" role="img" aria-label={`Weight trend from ${weights[0].weight.toFixed(1)} to ${weights[weights.length - 1].weight.toFixed(1)} kilograms`} preserveAspectRatio="none">
      {[20, 54, 88].map((y) => <line key={y} x1="3" x2="97" y1={y} y2={y} className={styles.gridLine} />)}
      <path d={path} className={styles.weightPath} />
      {points.map((point) => <circle key={point.date} cx={point.x} cy={point.y} r="1.8" className={styles.weightPoint}><title>{dateLabel(point.date)}: {point.weight.toFixed(1)} kg</title></circle>)}
    </svg>
    <div className={styles.chartAxis}><span>{dateLabel(weights[0].date)}</span><span>{dateLabel(weights[weights.length - 1].date)}</span></div>
  </>;
}

function ConsistencyChart({ days }) {
  const checked = new Set(days.filter((day) => day.checkin).map((day) => day.date));
  const today = new Date();
  const squares = Array.from({ length: 35 }, (_, index) => {
    const day = new Date(today.getFullYear(), today.getMonth(), today.getDate() - 34 + index);
    const key = dateKey(day);
    return { key, checkedIn: checked.has(key) };
  });
  return <>
    <div className={styles.consistencyGrid} aria-label="Check-ins across the past 35 days">
      {squares.map(({ key, checkedIn }) => <span key={key} className={checkedIn ? styles.consistencyDone : ''} title={`${dateLabel(key, { month: 'short', day: 'numeric' })}${checkedIn ? ' · checked in' : ''}`} />)}
    </div>
    <div className={styles.consistencyLegend}><span><i className={styles.consistencyDone} />Checked in</span><span><i />No check-in</span></div>
  </>;
}

function Modal({ label, onClose, children }) {
  useEffect(() => {
    const onKey = (event) => { if (event.key === 'Escape') onClose(); };
    window.addEventListener('keydown', onKey);
    const previous = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    return () => { window.removeEventListener('keydown', onKey); document.body.style.overflow = previous; };
  }, [onClose]);
  return <div className={styles.modalBackdrop} onClick={onClose}>
    <div className={styles.modalPanel} role="dialog" aria-modal="true" aria-label={label} onClick={(event) => event.stopPropagation()}>{children}</div>
  </div>;
}

function streakRuns(days) {
  const keys = days.filter((day) => day.checkin).map((day) => day.date).sort();
  const runs = [];
  let start = null; let prev = null; let count = 0;
  for (const key of keys) {
    const expected = prev ? (() => { const d = dateFromKey(prev); d.setDate(d.getDate() + 1); return dateKey(d); })() : null;
    if (prev && key === expected) { count += 1; } else { if (start) runs.push({ start, end: prev, days: count }); start = key; count = 1; }
    prev = key;
  }
  if (start) runs.push({ start, end: prev, days: count });
  return runs.reverse();
}

function StreakHistory({ days, current, onClose }) {
  const runs = streakRuns(days);
  const best = Math.max(0, ...runs.map((run) => run.days));
  const fmt = (key) => dateLabel(key, { day: 'numeric', month: 'short' });
  return <section className={styles.dayDetail} aria-labelledby="streak-title">
    <div className={styles.detailHeader}>
      <div><span className={styles.eyebrow}>STREAK HISTORY</span><h2 id="streak-title">{current} {current === 1 ? 'day' : 'days'} and counting</h2></div>
      <button className={styles.iconButton} type="button" aria-label="Close streak history" onClick={onClose}><X size={18} /></button>
    </div>
    <div className={styles.streakSummary}><div><span>Current</span><strong>{current}</strong></div><div><span>Best</span><strong>{best}</strong></div><div><span>Check-ins</span><strong>{days.filter((day) => day.checkin).length}</strong></div></div>
    <ol className={styles.streakList}>{runs.map((run) => <li key={run.start}>
      <span><b>{run.days} {run.days === 1 ? 'day' : 'days'}</b><small>{run.start === run.end ? fmt(run.start) : `${fmt(run.start)} to ${fmt(run.end)}`}</small></span>
      <i style={{ width: `${Math.max(6, Math.round((run.days / (best || 1)) * 100))}%` }} />
    </li>)}</ol>
  </section>;
}

function DayDetail({ day, onClose }) {
  const macros = summarizeMacros(day.meals);
  const note = day.checkin?.caption || day.checkin?.note || day.workouts.find((workout) => workout.notes)?.notes;
  return <section className={styles.dayDetail} aria-labelledby="day-detail-title">
    <div className={styles.detailHeader}>
      <div><span className={styles.eyebrow}>DAY {day.number}</span><h2 id="day-detail-title">{dateLabel(day.date, { weekday: 'long', month: 'long', day: 'numeric' })}</h2></div>
      <button className={styles.iconButton} type="button" aria-label="Close day details" onClick={onClose}><X size={18} /></button>
    </div>
    <div className={styles.detailGrid}>
      <div className={styles.detailPhoto}><Photo src={day.checkin?.photoUrl} alt={`Check-in photo for ${dateLabel(day.date)}`} label="No check-in photo" /></div>
      <div className={styles.detailCopy}>
        <section><h3><Sparkles size={16} />Training</h3>{day.workouts.length ? <div className={styles.detailRows}>{day.workouts.map((workout) => <article className={styles.workoutRow} key={workout.id}>
          <strong>{workout.activity}</strong><span>{workout.reps} reps{workout.duration_seconds ? ` · ${Math.round(workout.duration_seconds / 60)} min` : ''}</span>
          {workout.entries.length > 0 && <small>{workout.entries.map((entry) => `${entry.exercise}${entry.reps ? ` · ${entry.reps} reps` : ''}${entry.weight_kg ? ` · ${entry.weight_kg} kg` : ''}`).join(' / ')}</small>}
        </article>)}</div> : <p className={styles.mutedLine}>No workout logged for this day.</p>}</section>
        <section><h3><Utensils size={16} />Meals</h3>{day.meals.length ? <div className={styles.detailRows}>{day.meals.map((meal) => <article className={styles.mealRow} key={meal.id}>
          <strong>{meal.meal_type}</strong><span>{meal.items.map((item) => item.name).join(', ') || meal.notes || 'Meal logged'}</span>
          <small>{Math.round(meal.items.reduce((sum, item) => sum + (Number(item.protein_g) || 0), 0))} g protein</small>
        </article>)}<small className={styles.macroLine}>{macros.calories} kcal · {macros.protein_g} g protein · {macros.carbs_g} g carbs · {macros.fat_g} g fat</small></div> : <p className={styles.mutedLine}>No meals logged for this day.</p>}</section>
        <section><h3><CalendarDays size={16} />Note</h3><p className={styles.noteText}>{note || 'No note saved for this day. Add a caption with your next check-in.'}</p></section>
      </div>
    </div>
    {day.checkin?.weight_kg && <div className={styles.weightBadge}><Scale size={15} />{Number(day.checkin.weight_kg).toFixed(1)} kg</div>}
  </section>;
}

function Comparison({ photoDays }) {
  const first = photoDays[0]?.date ?? '';
  const last = photoDays[photoDays.length - 1]?.date ?? first;
  const [beforeDate, setBeforeDate] = useState(first);
  const [afterDate, setAfterDate] = useState(last);
  const [position, setPosition] = useState(50);
  useEffect(() => { setBeforeDate(first); setAfterDate(last); }, [first, last]);
  const before = photoDays.find((day) => day.date === beforeDate);
  const after = photoDays.find((day) => day.date === afterDate);

  if (photoDays.length < 2) return <EmptyState title="Two photos make a comparison" body="Add at least two photo check-ins. Then drag the divider to see how your progress changed over time." />;
  return <section className={styles.compareSection}>
    <div className={styles.comparePickers}>
      <label><span>Before</span><select value={beforeDate} onChange={(event) => { const next = event.target.value; setBeforeDate(next); if (next === afterDate) setAfterDate(photoDays.find((day) => day.date !== next)?.date ?? ''); }}>{photoDays.map((day) => <option key={day.date} value={day.date}>Day {day.number} · {dateLabel(day.date)}</option>)}</select></label>
      <label><span>After</span><select value={afterDate} onChange={(event) => { const next = event.target.value; setAfterDate(next); if (next === beforeDate) setBeforeDate(photoDays.find((day) => day.date !== next)?.date ?? ''); }}>{photoDays.map((day) => <option key={day.date} value={day.date}>Day {day.number} · {dateLabel(day.date)}</option>)}</select></label>
    </div>
    <div className={styles.sideBySide}>
      {[before, after].map((day, index) => <article key={day.date}><Photo src={day.checkin.photoUrl} alt={`${index ? 'After' : 'Before'} photo from day ${day.number}`} /><span>{index ? 'AFTER' : 'BEFORE'} · DAY {day.number}</span><small>{dateLabel(day.date)}</small></article>)}
    </div>
    <div className={styles.sliderIntro}><div><h2>Drag to compare</h2><p>Move the handle to reveal each day.</p></div><span>{position}%</span></div>
    <div className={styles.comparisonStage} style={{ '--compare-position': `${position}%` }}>
      <Photo src={after.checkin.photoUrl} alt={`After photo from day ${after.number}`} className={styles.compareBase} />
      <div className={styles.compareReveal}><Photo src={before.checkin.photoUrl} alt={`Before photo from day ${before.number}`} className={styles.compareOverlay} /></div>
      <div className={styles.compareDivider} aria-hidden="true"><span><ArrowLeft size={13} /><ArrowRight size={13} /></span></div>
      <span className={`${styles.compareTag} ${styles.compareBefore}`}>DAY {before.number}</span><span className={`${styles.compareTag} ${styles.compareAfter}`}>DAY {after.number}</span>
    </div>
    <label className={styles.rangeLabel}><span>Before</span><input type="range" min="0" max="100" value={position} onChange={(event) => setPosition(Number(event.target.value))} aria-label="Reveal before photo" /><span>After</span></label>
  </section>;
}

export default function JourneyPage() {
  const [status, setStatus] = useState('loading');
  const [data, setData] = useState({ days: [], profile: null });
  const [error, setError] = useState('');
  const [tab, setTab] = useState('days');
  const [selectedDate, setSelectedDate] = useState('');
  const [reelOpen, setReelOpen] = useState(false);
  const [streakOpen, setStreakOpen] = useState(false);

  const load = async () => {
    setStatus('loading'); setError('');
    try {
      const result = await loadJourneyData();
      setData(result); setStatus(result.status);
    } catch (cause) {
      setError(cause?.message || 'Check your connection and try again.'); setStatus('error');
    }
  };
  useEffect(() => { load(); }, []);
  useEffect(() => {
    if (status !== 'ready') return;
    try { const q = new URLSearchParams(window.location.search); if (q.get('reel') === '1') setReelOpen(true); if (q.get('streak') === '1') setStreakOpen(true); } catch { /* ignore */ }
  }, [status]);

  const selectedDay = data.days.find((day) => day.date === selectedDate);
  const photoDays = useMemo(() => data.days.filter((day) => day.checkin?.photoUrl), [data.days]);
  const checkinCount = data.days.filter((day) => day.checkin).length;
  const streak = getStreakLength(data.days);
  const weightDays = data.days.filter((day) => Number(day.checkin?.weight_kg) > 0);
  const lastWeight = weightDays.at(-1)?.checkin.weight_kg;

  return <main className={styles.journeyPage}>
    <div className={styles.pageWrap}>
      <TopBar active="journey" />
      <section className={styles.pageHeading}>
        <div><span className={styles.eyebrow}>YOUR PROGRESS, DAY BY DAY</span><h1>Your journey.</h1><p>Every photo, session and small win in one place.</p></div>
        <div className={styles.headingMark}><Images size={22} /><span>{checkinCount} days logged</span></div>
      </section>

      {status !== 'ready' ? <LoadState status={status} error={error} retry={load} /> : !data.days.length ? <EmptyState title="Your first day starts here" body="Take a check-in after your next workout. Your photos, training, meals and notes will gather here as you go." action="Back to Showup" href="/" /> : <>
        <section className={styles.statsRow} aria-label="Journey summary">
          <button type="button" className={styles.statButton} onClick={() => setStreakOpen(true)} aria-haspopup="dialog"><span>Current streak <ChevronRight size={13} /></span><strong>{streak}<small> {streak === 1 ? 'day' : 'days'}</small></strong></button>
          <div><span>Photo check-ins</span><strong>{photoDays.length}<small> photos</small></strong></div>
          <div><span>Latest weight</span><strong>{lastWeight ? `${Number(lastWeight).toFixed(1)}` : '—'}<small>{lastWeight ? ' kg' : ' not logged'}</small></strong></div>
        </section>

        <section className={styles.reelCard} aria-label="Transformation reel">
          <div><span className={styles.eyebrow}>NEW · TRANSFORMATION REEL</span><h2>Turn your check-ins into a video.</h2><p>{photoDays.length >= 2 ? `${photoDays.length} photos, one beat each, set to music. Ready to post.` : 'Add at least two photo check-ins and we will cut them into a reel with music.'}</p></div>
          <button type="button" className={styles.reelButton} disabled={photoDays.length < 2} onClick={() => setReelOpen(true)}><Play size={17} /> Make my reel</button>
        </section>

        <section className={styles.chartRow}>
          <article className={styles.chartPanel}><div className={styles.panelHeading}><div><span className={styles.eyebrow}>BODY WEIGHT</span><h2>Trend</h2></div><Scale size={18} /></div><WeightChart days={data.days} /></article>
          <article className={styles.chartPanel}><div className={styles.panelHeading}><div><span className={styles.eyebrow}>CONSISTENCY</span><h2>Last 5 weeks</h2></div><Check size={18} /></div><ConsistencyChart days={data.days} /></article>
        </section>

        <section className={styles.gallerySection}>
          <div className={styles.galleryHeading}><div><span className={styles.eyebrow}>THE GALLERY</span><h2>All your days</h2></div><div className={styles.segmented} role="tablist" aria-label="Journey view"><button role="tab" aria-selected={tab === 'days'} className={tab === 'days' ? styles.segmentSelected : ''} onClick={() => setTab('days')}>Days</button><button role="tab" aria-selected={tab === 'compare'} className={tab === 'compare' ? styles.segmentSelected : ''} onClick={() => setTab('compare')}>Compare</button></div></div>
          {tab === 'days' ? <>
            <div className={styles.galleryGrid}>
              {[...data.days].reverse().map((day) => <button key={day.date} type="button" className={`${styles.dayTile} ${selectedDate === day.date ? styles.dayTileSelected : ''}`} onClick={() => setSelectedDate(day.date)} aria-pressed={selectedDate === day.date}>
                <Photo src={day.checkin?.photoUrl} alt={`Day ${day.number} photo`} />
                <span className={styles.dayTileLabel}><b>DAY {day.number}</b><small>{dateLabel(day.date)}</small></span>
                {day.checkin?.weight_kg && <span className={styles.tileWeight}>{Number(day.checkin.weight_kg).toFixed(1)} kg</span>}
              </button>)}
            </div>
            {selectedDay && <Modal label={`Day ${selectedDay.number}`} onClose={() => setSelectedDate('')}><DayDetail day={selectedDay} onClose={() => setSelectedDate('')} /></Modal>}
          </> : <Comparison photoDays={photoDays} />}
        </section>
      </>}
      {streakOpen && <Modal label="Streak history" onClose={() => setStreakOpen(false)}><StreakHistory days={data.days} current={streak} onClose={() => setStreakOpen(false)} /></Modal>}
      {reelOpen && <TransformationReel photoDays={photoDays} streak={streak} name={data.profile?.display_name?.split(' ')[0]} onClose={() => setReelOpen(false)} />}
      <footer className={styles.footer}><span>showup</span><span>Your effort, kept.</span><a href="/meals">Meal history <ChevronRight size={15} /></a></footer>
    </div>
  </main>;
}
