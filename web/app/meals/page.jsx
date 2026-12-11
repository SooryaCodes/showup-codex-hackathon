'use client';

import { useEffect, useMemo, useState } from 'react';
import { ArrowRight, ChevronRight, Clock3, Flame, Image as ImageIcon, Utensils, X } from 'lucide-react';
import styles from './meals.module.css';
import { dateFromKey, loadJourneyData, summarizeMacros } from '../../lib/journey';

const dateLabel = (key, options = { weekday: 'short', month: 'short', day: 'numeric' }) =>
  new Intl.DateTimeFormat(undefined, options).format(dateFromKey(key));

function MealPhoto({ src, mealType }) {
  const [failed, setFailed] = useState(false);
  if (!src || failed) return <span className={styles.mealImageFallback} aria-hidden="true"><Utensils size={19} /></span>;
  return <img className={styles.mealImage} src={src} alt={`${mealType} meal`} onError={() => setFailed(true)} />;
}

const cap = (t) => (t ? t[0].toUpperCase() + t.slice(1) : 'Meal');
/** "Snack", or "Snack 2" when the same type shows up more than once in a day. */
function mealLabel(meal, meals) {
  const same = meals.filter((m) => m.meal_type === meal.meal_type);
  if (same.length < 2) return cap(meal.meal_type);
  return `${cap(meal.meal_type)} ${same.indexOf(meal) + 1}`;
}

const fmtNum = (n) => (Number.isInteger(n) ? String(n) : String(Math.round(n * 10) / 10));
/** "4 g protein · 1 cup · 205 kcal" */
function itemSummary(item) {
  const parts = [`${Math.round(Number(item.protein_g) || 0)} g protein`];
  const qty = Number(item.quantity);
  if (qty > 0) parts.push([fmtNum(qty), item.unit].filter(Boolean).join(' '));
  if (Number(item.calories) > 0) parts.push(`${Math.round(Number(item.calories))} kcal`);
  return parts.join(' · ');
}

function MealDetail({ meal, label, onClose }) {
  useEffect(() => {
    const onKey = (event) => { if (event.key === 'Escape') onClose(); };
    window.addEventListener('keydown', onKey);
    const previous = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    return () => { window.removeEventListener('keydown', onKey); document.body.style.overflow = previous; };
  }, [onClose]);
  const macros = summarizeMacros([meal]);
  return <div className={styles.modalBackdrop} onClick={onClose}>
    <section className={styles.modal} role="dialog" aria-modal="true" aria-label={`${label} details`} onClick={(event) => event.stopPropagation()}>
      <button type="button" className={styles.modalClose} onClick={onClose} aria-label="Close" autoFocus><X size={18} /></button>
      {meal.photoUrl ? <img className={styles.modalPhoto} src={meal.photoUrl} alt={`${label} photo`} /> : <div className={styles.modalPhotoFallback}><Utensils size={28} /></div>}
      <div className={styles.modalBody}>
        <span className={styles.eyebrow}>{new Date(meal.eaten_at).toLocaleString('en-IN', { weekday: 'short', day: 'numeric', month: 'short', hour: 'numeric', minute: '2-digit', hour12: true })}</span>
        <h2>{label}</h2>
        <p className={styles.modalTotals}><b>{macros.protein_g} g protein</b>{macros.calories > 0 && <span> · {macros.calories} kcal</span>}</p>
        {meal.items.length ? <ul className={styles.modalItems}>{meal.items.map((item) => <li key={item.id}><strong>{item.name}</strong><span>{itemSummary(item)}</span></li>)}</ul> : <p className={styles.muted}>{meal.notes || 'No items saved for this meal.'}</p>}
      </div>
    </section>
  </div>;
}

function TopBar() {
  return <header className={styles.topbar}>
    <a href="/" className={styles.brand} aria-label="Showup home"><img src="/brand/showup-mark.png" alt="" width="28" height="28" style={{ borderRadius: 8 }} /><span>showup</span></a>
    <nav className={styles.topNav} aria-label="Your progress"><a href="/journey">Journey</a><a href="/meals" aria-current="page">Meals</a></nav>
  </header>;
}

function EmptyState({ title, body, action = 'Return to Showup', onClick }) {
  return <section className={styles.emptyState}><img src="/art/empty-meals.jpg" alt="" width="132" height="132" style={{ objectFit: 'contain' }} /><h2>{title}</h2><p>{body}</p>{onClick ? <button className={styles.actionButton} type="button" onClick={onClick}>{action}<ArrowRight size={16} /></button> : <a className={styles.actionButton} href="/">{action}<ArrowRight size={16} /></a>}</section>;
}

function MacroCard({ label, value, unit, target, accent = false }) {
  const progress = target ? Math.min(100, Math.round((value / target) * 100)) : null;
  return <article className={`${styles.macroCard} ${accent ? styles.macroAccent : ''}`}>
    <span>{label}</span>
    <strong>{Math.round(value)}<small> {unit}</small></strong>
    {target ? <><div className={styles.progressTrack}><i style={{ width: `${progress}%` }} /></div><small className={styles.macroMeta}>{value >= target ? `${Math.round(value - target)} g over ${target} g target` : `${Math.round(target - value)} g to ${target} g target`}</small></> : <small className={styles.macroMeta}>Logged today</small>}
  </article>;
}

export default function MealsPage() {
  const [status, setStatus] = useState('loading');
  const [data, setData] = useState({ days: [], profile: null });
  const [error, setError] = useState('');
  const [selectedDate, setSelectedDate] = useState('');
  const [openMeal, setOpenMeal] = useState(null);

  const load = async () => {
    setStatus('loading'); setError('');
    try {
      const result = await loadJourneyData();
      setData(result); setStatus(result.status);
      const mealDay = [...result.days].reverse().find((day) => day.meals.length);
      if (mealDay) setSelectedDate((current) => current || mealDay.date);
    } catch (cause) {
      setError(cause?.message || 'Check your connection and try again.'); setStatus('error');
    }
  };
  useEffect(() => { load(); }, []);

  const mealDays = useMemo(() => [...data.days].filter((day) => day.meals.length).reverse(), [data.days]);
  const selectedDay = mealDays.find((day) => day.date === selectedDate) || mealDays[0];
  const totals = selectedDay ? summarizeMacros(selectedDay.meals) : { calories: 0, protein_g: 0, carbs_g: 0, fat_g: 0 };
  const proteinTarget = Number(data.profile?.protein_target_g) || 0;
  const photoMeals = useMemo(() => mealDays.flatMap((day) => day.meals.filter((meal) => meal.photoUrl).map((meal) => ({ meal, day }))).sort((a, b) => new Date(b.meal.eaten_at) - new Date(a.meal.eaten_at)).slice(0, 24), [mealDays]);
  const proteinProgress = proteinTarget ? Math.min(100, Math.round((totals.protein_g / proteinTarget) * 100)) : 0;

  return <main className={styles.mealsPage}>
    <div className={styles.pageWrap}>
      <TopBar />
      <section className={styles.pageHeading}>
        <div><span className={styles.eyebrow}>FOOD, OVER TIME</span><h1>Meals.</h1><p>Your day-by-day food log, with the totals next to your target.</p></div>
        <span className={styles.headingMark}><Utensils size={20} /></span>
      </section>
      {status === 'loading' ? <div className={styles.loadState} role="status">Loading your meal history…</div> : status === 'unavailable' ? <EmptyState title="Connect your account" body="Your meal history syncs to your Showup account. Check the connection and try again." /> : status === 'signed_out' ? <EmptyState title="Meals stay with your account" body="Sign in to see meals from each day and compare your protein with your target." action="Sign in" onClick={() => { window.location.href = '/#SignIn'; }} /> : status === 'error' ? <EmptyState title="We couldn't load your meals" body={error} action="Retry" onClick={load} /> : !mealDays.length ? <EmptyState title="A useful food history starts with one meal" body="Snap a photo of your plate and Buddy fills in the protein and calories. Each meal earns 5 points, and each day adds up here." action="Log a meal" onClick={() => { window.location.href = '/#MealCapture'; }} /> : <>
        <section className={styles.summary}>
          <div className={styles.summaryTitle}><div><span className={styles.eyebrow}>SELECTED DAY</span><h2>{dateLabel(selectedDay.date, { weekday: 'long', month: 'long', day: 'numeric' })}</h2></div><strong>{selectedDay.meals.length}<small> {selectedDay.meals.length === 1 ? 'meal' : 'meals'}</small></strong></div>
          <div className={styles.proteinHero}>
            <div className={styles.proteinRing} style={{ '--protein-progress': `${proteinProgress}%` }}><div><strong>{totals.protein_g}</strong><small>grams</small></div></div>
            <div className={styles.proteinCopy}><span>Protein for this day</span><strong>{totals.protein_g}<small> / {proteinTarget || '—'} g</small></strong><div className={styles.progressTrack}><i style={{ width: `${proteinTarget ? proteinProgress : 0}%` }} /></div><small>{proteinTarget ? proteinProgress >= 100 ? `${totals.protein_g - proteinTarget} g over your target` : `${Math.max(0, proteinTarget - totals.protein_g)} g left to your target` : 'Set a protein target in your plan to track it here'}</small></div>
          </div>
          <div className={styles.macroGrid}>
            <MacroCard label="Calories" value={totals.calories} unit="kcal" />
            <MacroCard label="Protein" value={totals.protein_g} unit="g" target={proteinTarget || undefined} accent />
            {totals.carbs_g > 0 && <MacroCard label="Carbs" value={totals.carbs_g} unit="g" />}
            {totals.fat_g > 0 && <MacroCard label="Fat" value={totals.fat_g} unit="g" />}
          </div>
        </section>

        {photoMeals.length > 0 && <section className={styles.photoHistory} aria-labelledby="photo-history-heading">
          <div className={styles.sectionHeading}><div><span className={styles.eyebrow}>PHOTO HISTORY</span><h2 id="photo-history-heading">Your plates</h2></div><span>{photoMeals.length} {photoMeals.length === 1 ? 'photo' : 'photos'}</span></div>
          <div className={styles.photoGrid}>
            {photoMeals.map(({ meal, day }) => <button type="button" key={meal.id} className={styles.photoTile} onClick={() => setOpenMeal({ meal, label: mealLabel(meal, day.meals) })}>
              <img src={meal.photoUrl} alt={`${mealLabel(meal, day.meals)} on ${dateLabel(day.date)}`} loading="lazy" />
              <span><b>{summarizeMacros([meal]).protein_g} g protein</b><small>{dateLabel(day.date, { day: 'numeric', month: 'short' })} · {cap(meal.meal_type)}</small></span>
            </button>)}
          </div>
        </section>}

        <div className={styles.historyLayout}>
          <section className={styles.dayPicker} aria-labelledby="history-heading">
            <div className={styles.sectionHeading}><div><span className={styles.eyebrow}>HISTORY</span><h2 id="history-heading">By day</h2></div><span>{mealDays.length} {mealDays.length === 1 ? 'day' : 'days'}</span></div>
            <div className={styles.dayList}>
              {mealDays.map((day) => <button type="button" key={day.date} className={`${styles.dayRow} ${selectedDay?.date === day.date ? styles.dayRowSelected : ''}`} onClick={() => setSelectedDate(day.date)} aria-pressed={selectedDay?.date === day.date}>
                <span className={styles.dayStamp}><strong>{dateLabel(day.date, { day: 'numeric' })}</strong><small>{dateLabel(day.date, { month: 'short' })}</small></span>
                <span className={styles.dayRowCopy}><strong>{dateLabel(day.date, { weekday: 'long' })}</strong><small>{day.meals.length} {day.meals.length === 1 ? 'meal' : 'meals'} logged</small></span>
                <span className={styles.dayProtein}>{summarizeMacros(day.meals).protein_g}<small>g</small></span><ChevronRight size={16} />
              </button>)}
            </div>
          </section>

          <section className={styles.mealList} aria-labelledby="meal-list-heading">
            <div className={styles.sectionHeading}><div><span className={styles.eyebrow}>FOOD LOG</span><h2 id="meal-list-heading">What you ate</h2></div><span>{dateLabel(selectedDay.date)}</span></div>
            {selectedDay.meals.map((meal) => {
              const mealMacros = summarizeMacros([meal]);
              return <button type="button" className={styles.mealCard} key={meal.id} onClick={() => setOpenMeal({ meal, label: mealLabel(meal, selectedDay.meals) })}>
                <MealPhoto src={meal.photoUrl} mealType={meal.meal_type} />
                <div className={styles.mealCopy}><div className={styles.mealTitle}><h3>{mealLabel(meal, selectedDay.meals)}</h3><span><Clock3 size={13} />{new Date(meal.eaten_at).toLocaleTimeString('en-IN', { hour: 'numeric', minute: '2-digit', hour12: true })}</span></div>
                  <p>{meal.items.map((item) => item.name).join(', ') || meal.notes || 'Meal logged'}</p>
                  <div className={styles.mealMacroLine}><span><b>{mealMacros.protein_g} g</b> protein</span>{mealMacros.calories > 0 && <span>{mealMacros.calories} kcal</span>}{mealMacros.carbs_g > 0 && <span>{mealMacros.carbs_g} g carbs</span>}{mealMacros.fat_g > 0 && <span>{mealMacros.fat_g} g fat</span>}</div>
                </div>
                <ChevronRight size={16} className={styles.mealChevron} />
              </button>;
            })}
            <p className={styles.targetNote}><Flame size={14} />Protein is compared with your saved daily target. Calories, carbs and fat are shown as logged totals because no targets are saved for them yet.</p>
          </section>
        </div>
      </>}
      {openMeal && <MealDetail meal={openMeal.meal} label={openMeal.label} onClose={() => setOpenMeal(null)} />}
      <footer className={styles.footer}><span>showup</span><span>Small choices add up.</span><a href="/journey">Open your journey <ChevronRight size={15} /></a></footer>
    </div>
  </main>;
}
