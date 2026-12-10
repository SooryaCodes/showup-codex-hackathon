'use client';

import { useEffect, useMemo, useRef, useState } from 'react';
import {
  ArrowDownToLine, ArrowLeft, ArrowRight, ArrowUpFromLine, CalendarDays,
  Camera, Check, ChevronDown, ChevronRight, CircleHelp, Clock3, Flame,
  Heart, Image as ImageIcon, MessageCircle, Mic, Minus, MoreHorizontal,
  Pause, Play, Plus, RotateCcw, ScanLine, Send, Settings2, Share2,
  Sparkles, Trophy, Utensils, Video, X, Zap, House, Users, UserRound,
} from 'lucide-react';
import styles from './food-progress.module.css';
import { createMealLog, mealTypeFor } from '../../lib/supabase/flow-persistence';
import { chatWithBuddy, estimateMealPhoto, mealImageToDataUrl } from '../../lib/buddy';
import { createSupabaseBrowserClient } from '../../lib/supabase/client';

const asset = (name) => `/assets/${name}`;
const mealSeed = [
  { name: 'Chicken', protein: 21, image: 'meal_chicken.png' },
  { name: 'Rice', protein: 4, image: 'meal_rice.png' },
  { name: 'Egg', protein: 6, image: 'meal_egg.png' },
  { name: 'Salad', protein: 1, image: 'meal_salad.png' },
];
const cards = [
  { day: 23, workout: 'Push', bg: 'bg_pink.jpg' },
  { day: 22, workout: 'Legs', bg: 'bg_violet.jpg' },
  { day: 21, workout: 'Pull', bg: null },
  { day: 20, workout: 'MMA', bg: 'bg_violet.jpg' },
  { day: 19, workout: 'Run', bg: 'bg_pink.jpg' },
  { day: 18, workout: 'Push', bg: null },
];
const memoriesSeed = [
  ['Weekly split', 'Push · Pull · Legs · MMA ×3 · Run'],
  ['Protein target', '130 g a day'],
  ['Injuries', 'None right now'],
  ['Prefers to train', 'Evenings, 6–8 PM'],
  ['Food', 'Vegetarian on Mon and Thu'],
];

function IconButton({ label, onClick, dark = false, children }) {
  return <button className={`${styles.iconButton} ${dark ? styles.iconButtonDark : ''}`} aria-label={label} onClick={onClick} type="button">{children}</button>;
}

function Header({ title, caption, back, right, dark = false }) {
  return <header className={`${styles.header} ${dark ? styles.headerDark : ''}`}>
    <IconButton label="Back" dark={dark} onClick={back}><ArrowLeft size={19} /></IconButton>
    <div className={styles.headerTitle}><h1>{title}</h1>{caption && <span>{caption}</span>}</div>
    <div className={styles.headerAction}>{right}</div>
  </header>;
}

function TabBar({ navigate, active = 'Today' }) {
  const tabs = [
    ['Today', 'home'], ['Royale', 'royale'], ['Check in', 'checkin'], ['Crew', 'crew'], ['Profile', 'profile'],
  ];
  const icons = [<House key="today" />, <Zap key="royale" />, <Plus key="plus" />, <Users key="crew" />, <UserRound key="profile" />];
  const routes = ['Main', 'RoyaleHub', 'Camera', 'Crew', 'Profile'];
  return <nav className={styles.tabBar} aria-label="Main navigation">
    {tabs.map(([label], index) => <button key={label} aria-label={label} aria-current={active === label ? 'page' : undefined} className={`${styles.tabItem} ${active === label ? styles.tabActive : ''} ${index === 2 ? styles.tabCheckin : ''}`} onClick={() => navigate(routes[index])} type="button">{icons[index]}</button>)}
  </nav>;
}

function PrimaryButton({ children, onClick, dark = true, className = '', type = 'button' }) {
  return <button type={type} className={`${styles.primaryButton} ${dark ? styles.primaryDark : styles.primaryLight} ${className}`} onClick={onClick}>{children}</button>;
}

function MacroRing({ value = 116, total = 130 }) {
  const circumference = 2 * Math.PI * 40;
  return <svg className={styles.macroRing} viewBox="0 0 96 96" role="img" aria-label={`${value} of ${total} grams protein`}>
    <circle cx="48" cy="48" r="40" className={styles.ringTrack} />
    <circle cx="48" cy="48" r="40" className={styles.ringFill} style={{ strokeDasharray: circumference, strokeDashoffset: circumference * (1 - value / total) }} />
  </svg>;
}

function MealCapture({ navigate, toast, mode, setMode, flash, setFlash, notes, setNotes, photoUrl, onMealEstimate }) {
  const modes = ['Photo', 'Describe'];
  const photoInput = useRef(null);
  const libraryInput = useRef(null);
  const [analyzing, setAnalyzing] = useState(false);
  const [photoPreview, setPhotoPreview] = useState(photoUrl);

  const estimateImage = async (event) => {
    const file = event.target.files?.[0];
    event.target.value = '';
    if (!file) return;
    setAnalyzing(true);
    try {
      const image = await mealImageToDataUrl(file);
      setPhotoPreview(image);
      const estimate = await estimateMealPhoto({ image });
      if (estimate.dish_name === 'No meal detected') {
        toast('Buddy couldn’t spot a meal. Try another photo.');
        return;
      }
      onMealEstimate(estimate, image);
      navigate('Meal');
    } catch (error) {
      toast(error instanceof Error ? error.message : 'Could not estimate this meal.');
    } finally {
      setAnalyzing(false);
    }
  };

  const estimateDescription = async () => {
    const description = notes.trim();
    if (!description) { toast('Describe your meal first'); return; }
    setAnalyzing(true);
    try {
      const estimate = await estimateMealPhoto({ description });
      if (estimate.dish_name === 'No meal detected') {
        toast('Buddy couldn’t identify that meal. Try another description.');
        return;
      }
      setPhotoPreview(null);
      onMealEstimate(estimate, null);
      navigate('Meal');
    } catch (error) {
      toast(error instanceof Error ? error.message : 'Could not estimate this meal.');
    } finally {
      setAnalyzing(false);
    }
  };

  const captureMeal = () => {
    if (analyzing) return;
    if (mode === 'Describe') { estimateDescription(); return; }
    if (mode === 'Barcode') { toast('Barcode scanning is not connected yet.'); return; }
    photoInput.current?.click();
  };

  return <main className={`${styles.cameraScreen} ${flash ? styles.flashOn : ''}`}>
    <Header title="Log a meal" caption={`${mealTypeFor().replace(/^./, (c) => c.toUpperCase())} · ${new Date().toLocaleTimeString('en-IN', { hour: 'numeric', minute: '2-digit', hour12: true })}`} dark back={() => navigate('Main')} right={<IconButton label="Flash" dark onClick={() => setFlash(!flash)}><Zap size={19} fill={flash ? 'currentColor' : 'none'} /></IconButton>} />
    <section className={styles.viewfinder} aria-label="Meal camera preview">
      {photoPreview ? <img src={photoPreview} alt="Your meal" /> : <div className={styles.viewfinderEmpty}><Utensils size={34} /><span>Snap your plate or pick a photo. Buddy guesses the protein and calories.</span></div>}
      <div className={styles.scanFrame} aria-hidden="true"><i /><i /><i /><i /><span /></div>
      <div className={styles.reading}><i />{analyzing ? 'Estimating protein and calories…' : mode === 'Barcode' ? 'Line up the barcode in frame' : mode === 'Describe' ? 'Describe what is on your plate' : 'Tap the button to take a photo'}</div>
      {mode === 'Describe' && <input className={styles.describeInput} value={notes} onChange={(event) => setNotes(event.target.value)} placeholder="e.g. chicken, rice and greens" aria-label="Describe your meal" disabled={analyzing} />}
    </section>
    <div className={styles.captureModes} role="group" aria-label="Meal capture method">{modes.map((option) => <button type="button" key={option} disabled={analyzing} onClick={() => setMode(option)} className={mode === option ? styles.modeSelected : ''} aria-pressed={mode === option}>{option}</button>)}</div>
    <div className={styles.cameraControls}>
      <button type="button" className={styles.lastMeal} onClick={() => navigate('Nutrition')}><span className={styles.lastMealIcon}><Utensils size={18} /></span><span>My meals</span></button>
      <button type="button" className={styles.captureShutter} aria-label={analyzing ? 'Estimating meal' : mode === 'Describe' ? 'Estimate described meal' : 'Capture meal'} onClick={captureMeal} disabled={analyzing}><i /></button>
      <button type="button" className={styles.libraryButton} onClick={() => libraryInput.current?.click()} disabled={analyzing}><span><ImageIcon size={20} /></span><small>Library</small></button>
    </div>
    <input ref={photoInput} type="file" accept="image/*" capture="environment" onChange={estimateImage} hidden />
    <input ref={libraryInput} type="file" accept="image/*" onChange={estimateImage} hidden />
    <p className={styles.cameraFootnote}>AI estimates protein per item. You can edit every number.</p>
  </main>;
}

function Meal({ items, setItems, navigate, toast, logged, onLog, logging, dishName, photoUrl, estimatedCalories }) {
  const [editing, setEditing] = useState(false);
  const protein = items.reduce((sum, item) => sum + item.protein, 0);
  const [day, setDay] = useState({ eaten: 0, target: 120 });
  useEffect(() => {
    const supabase = createSupabaseBrowserClient();
    supabase?.auth.getUser().then(async ({ data }) => {
      if (!data?.user) return;
      const start = new Date(); start.setHours(0, 0, 0, 0);
      const [{ data: profile }, { data: meals }] = await Promise.all([
        supabase.from('profiles').select('protein_target_g').eq('id', data.user.id).maybeSingle(),
        supabase.from('meals').select('meal_items(protein_g)').eq('user_id', data.user.id).gte('eaten_at', start.toISOString()),
      ]);
      const eaten = Math.round((meals || []).flatMap((m) => m.meal_items || []).reduce((sum, i) => sum + Number(i.protein_g || 0), 0));
      setDay({ eaten, target: profile?.protein_target_g || 120 });
    }).catch(() => {});
  }, [logged]);
  // Before logging, today's total plus this meal; after logging, the saved total already includes it.
  const total = logged ? day.eaten : day.eaten + protein;
  const target = day.target;
  const left = Math.max(target - total, 0);
  const tip = left === 0 ? 'Protein goal hit for today. Nice.' : left <= 25 ? `${left} g to go: a glass of milk or a bowl of curd covers it.` : `${left} g to go: aim for ${Math.ceil(left / 30)} more protein-rich ${Math.ceil(left / 30) === 1 ? 'meal' : 'meals'} today.`;
  return <main className={styles.page}>
    <Header title={dishName || 'Lunch'} caption={`Today, ${new Date().toLocaleTimeString('en-IN', { hour: 'numeric', minute: '2-digit', hour12: true })}`} back={() => navigate('Main')} right={<IconButton label="Retake photo" onClick={() => navigate('MealCapture')}><Camera size={19} /></IconButton>} />
    <section className={styles.mealPhoto}>
      <img src={photoUrl || asset('meal.jpg')} alt={`Meal photo: ${dishName || 'lunch'}`} />
      <span className={styles.proteinBadge}>{estimatedCalories != null ? `${estimatedCalories} kcal · ` : ''}+{protein} g protein</span>
      {items.slice(0, 4).map((item, index) => <span key={`${item.name}-${index}`} className={`${styles.foodTag} ${[styles.tagChicken, styles.tagRice, styles.tagEgg, styles.tagSalad][index]}`}>{item.name}</span>)}
    </section>
    <div className={styles.sectionTitle}><h2>Breakdown</h2><button type="button" onClick={() => setEditing(!editing)}>{editing ? 'Done editing' : 'AI estimate · tap to edit'}</button></div>
    <section className={styles.foodGrid} aria-label="Protein per item">{items.map((item, index) => <article key={item.name} className={styles.foodItem}>
      {item.image ? <img src={asset(item.image)} alt={item.name} /> : <span className={styles.mealIcon}><Utensils size={19} /></span>}
      {editing ? <div className={styles.gramsEditor}><button type="button" aria-label={`Less ${item.name} protein`} onClick={() => setItems(items.map((entry, i) => i === index ? { ...entry, protein: Math.max(0, entry.protein - 1) } : entry))}><Minus size={12} /></button><span>{item.protein} g</span><button type="button" aria-label={`More ${item.name} protein`} onClick={() => setItems(items.map((entry, i) => i === index ? { ...entry, protein: entry.protein + 1 } : entry))}><Plus size={12} /></button></div> : <strong>{item.protein} g <small className={styles.proteinUnit}>protein</small></strong>}
      <span className={styles.foodName}><i className={index === 0 ? styles.violetDot : ''} />{item.name}</span>
      <span className={styles.foodMeta}>{[item.portion, item.calories ? `${item.calories} kcal` : ''].filter(Boolean).join(' · ')}</span>
    </article>)}</section>
    <section className={styles.proteinSummary}>
      <div className={styles.summaryHeading}><strong>{estimatedCalories != null ? `${estimatedCalories} kcal · ` : ''}{total} / {target} g today</strong><span>{left} g to go</span></div>
      <div className={styles.progressTrack}><i style={{ width: `${Math.min(total / target * 100, 100)}%` }} /></div>
      <div className={styles.summaryFooter}><p>{tip}</p><button type="button" disabled={logging || Boolean(logged)} onClick={onLog}>{logging ? 'Saving…' : logged ? 'Meal logged' : 'Log meal'}</button></div>
      {logged && <span className={styles.loggedMark}><Check size={14} />Logged</span>}
    </section>
    <TabBar navigate={navigate} />
  </main>;
}

function Nutrition({ navigate, toast, mealLogged }) {
  const [settingsOpen, setSettingsOpen] = useState(false);
  const proteinToday = 116 + (mealLogged?.protein ?? 0);
  const mealRows = [
    { title: 'Breakfast', time: '8:10 AM', detail: 'Oats, whey, banana', protein: '34 g', image: null },
    { title: 'Lunch', time: '1:40 PM', detail: 'Chicken, rice, egg, salad', protein: '32 g', image: 'meal.jpg' },
    { title: 'Snack', time: '5:00 PM', detail: 'Greek yogurt', protein: '18 g', image: null },
    { title: 'Dinner', time: 'pending', detail: `${Math.max(130 - proteinToday, 0)} g left to hit 130`, protein: '', image: null },
  ];
  if (mealLogged) {
    mealRows.unshift({
      title: 'Lunch · just logged',
      time: mealLogged.eatenAt.toLocaleTimeString('en-IN', { hour: 'numeric', minute: '2-digit', hour12: true }),
      detail: mealLogged.items.map((item) => item.name).join(', '),
      protein: `${mealLogged.protein} g`,
      image: 'meal.jpg',
    });
  }
  return <main className={styles.page}>
    <Header title="Food" caption="Today · 10 Dec" back={() => navigate('Main')} right={<IconButton label="Food settings" onClick={() => setSettingsOpen(!settingsOpen)}><Settings2 size={19} /></IconButton>} />
    {settingsOpen && <div className={styles.settingsNote} role="status">Daily protein target · 130 g</div>}
    <section className={styles.nutritionHero}><MacroRing value={proteinToday} /><div><span>Protein today</span><strong>{proteinToday}<small> / 130 g</small></strong><p>1,840 kcal · {mealLogged ? 4 : 3} meals</p></div></section>
    <section className={styles.mealRows} aria-label="Today's meals">{mealRows.map((row) => <button className={styles.mealRow} type="button" key={row.title} onClick={() => navigate(row.title === 'Dinner' ? 'MealCapture' : 'Meal')}>
      {row.image ? <img className={styles.mealThumb} src={asset(row.image)} alt="Lunch photo" /> : <span className={styles.mealIcon}><Utensils size={19} /></span>}
      <span className={styles.mealRowCopy}><strong>{row.title} <small>· {row.time}</small></strong><span>{row.detail}</span></span><b>{row.protein}</b>
    </button>)}</section>
    <section className={styles.weekCard}><div className={styles.weekHeading}><strong>This week</strong><span>4 of 7 days hit</span></div><div className={styles.weekBars}>{[['F',72],['S',86],['S',56],['M',88],['T',100],['W',68],['T',18]].map(([day, value], index) => <div key={`${day}-${index}`}><i className={index === 6 ? styles.todayBar : ''} style={{ height: `${value}%` }} /><span>{day}</span></div>)}</div></section>
    <PrimaryButton className={styles.stickyAction} onClick={() => navigate('MealCapture')}><Camera size={18} />Scan a meal</PrimaryButton>
  </main>;
}

function Buddy({ navigate, toast }) {
  const [message, setMessage] = useState('');
  // Chat survives leaving the screen (kept for this browser tab only).
  const [sent, setSent] = useState(() => {
    if (typeof window === 'undefined') return [];
    try { const saved = JSON.parse(window.sessionStorage.getItem('showup:buddyChat') || '[]'); return Array.isArray(saved) ? saved.filter((e) => e.reply) : []; } catch { return []; }
  });
  const [thinking, setThinking] = useState(false);
  const [name, setName] = useState('');
  const [about, setAbout] = useState(null);
  useEffect(() => {
    const supabase = createSupabaseBrowserClient();
    supabase?.auth.getUser().then(async ({ data }) => {
      if (!data?.user) return;
      const start = new Date(); start.setHours(0, 0, 0, 0);
      const [{ data: profile }, { data: meals }] = await Promise.all([
        supabase.from('profiles').select('display_name,goal,days_per_week,protein_target_g,split').eq('id', data.user.id).maybeSingle(),
        supabase.from('meals').select('meal_items(protein_g)').eq('user_id', data.user.id).gte('eaten_at', start.toISOString()),
      ]);
      setName((profile?.display_name || '').split(' ')[0]);
      const proteinToday = Math.round((meals || []).flatMap((m) => m.meal_items || []).reduce((sum, i) => sum + Number(i.protein_g || 0), 0));
      setAbout({ goal: profile?.goal || null, daysPerWeek: profile?.days_per_week || null, proteinTarget: profile?.protein_target_g || null, split: profile?.split || null, proteinToday });
    }).catch(() => {});
  }, []);
  useEffect(() => { try { sessionStorage.setItem('showup:buddyChat', JSON.stringify(sent.slice(-20))); } catch { /* storage off */ } }, [sent]);
  const send = async (value = message) => {
    const clean = value.trim(); if (!clean) return;
    if (thinking) return;
    const previousHistory = sent.flatMap((entry) => [
      { role: 'user', content: entry.user },
      { role: 'assistant', content: entry.reply },
    ]).filter((entry) => entry.content);
    const id = `${Date.now()}-${sent.length}`;
    setSent((current) => [...current, { id, user: clean, reply: '' }]);
    setMessage('');
    setThinking(true);
    try {
      const result = await chatWithBuddy({ message: clean, history: previousHistory, profile: about });
      setSent((current) => current.map((entry) => entry.id === id ? { ...entry, reply: String(result.reply || '').replace(/\*\*(.+?)\*\*/g, '$1').replace(/^#+\s*/gm, '') } : entry));
    } catch (error) {
      const raw = error instanceof Error ? error.message : '';
      const reply = /OPENAI_API_KEY|503|non-2xx|not switched on/i.test(raw) ? 'Buddy is not switched on yet. Ask the app owner to add the AI key.' : (raw || 'Buddy could not answer just now. Try again.');
      setSent((current) => current.map((entry) => entry.id === id ? { ...entry, reply, failed: true } : entry));
    } finally {
      setThinking(false);
    }
  };
  const suggestions = ['What should I eat tonight?', 'Plan my workout for today', 'How am I doing this week?'];
  return <main className={`${styles.page} ${styles.buddyPage}`}>
    <header className={styles.buddyHeader}><IconButton label="Back" onClick={() => navigate('Main')}><ArrowLeft size={19} /></IconButton><div className={styles.buddyTitle}><strong>Buddy</strong><span><i />Your AI coach · knows your check-ins and meals</span></div><IconButton label="What Buddy knows" onClick={() => navigate('BuddyMemory')}><MoreHorizontal size={21} /></IconButton></header>
    <section className={styles.chatThread} aria-label="Conversation with Buddy">
      <div className={`${styles.bubble} ${styles.buddyBubble}`}>Hi{name ? ` ${name}` : ''}! Ask me anything about your training or food. I can see your recent check-ins and meals, so my answers fit your week.</div>
      {sent.map((entry) => <div key={entry.id}>
        <div className={`${styles.bubble} ${styles.userBubble}`}>{entry.user}</div>
        {entry.reply && <div className={`${styles.bubble} ${styles.buddyBubble}`} role="status">{entry.reply}</div>}
      </div>)}
      {thinking && <div className={`${styles.bubble} ${styles.buddyBubble}`} role="status">Buddy is thinking…</div>}
    </section>
    {sent.length === 0 && <div className={styles.promptRow}>{suggestions.map((text) => <button key={text} type="button" disabled={thinking} onClick={() => send(text)}>{text}</button>)}</div>}
    <form className={styles.messageComposer} onSubmit={(event) => { event.preventDefault(); send(); }}><input value={message} onChange={(event) => setMessage(event.target.value)} aria-label="Message Buddy" placeholder="Ask Buddy" disabled={thinking} /><button type="submit" aria-label="Send message" disabled={thinking || !message.trim()}><Send size={18} /></button></form>
    <TabBar navigate={navigate} />
  </main>;
}

function BuddyMemory({ navigate, toast }) {
  const [items, setItems] = useState(null);
  const [newMemory, setNewMemory] = useState('');
  const labels = { goal: 'Goal', schedule: 'When you train', preference: 'Food and likes', barrier: 'What gets in the way', milestone: 'Wins', other: 'Note' };
  const supabase = createSupabaseBrowserClient();
  const load = async () => {
    const { data: auth } = await supabase.auth.getUser();
    if (!auth?.user) { setItems([]); return; }
    const { data } = await supabase.from('buddy_memories').select('id,category,memory').eq('user_id', auth.user.id).order('importance', { ascending: false }).order('created_at');
    setItems(data || []);
  };
  useEffect(() => { if (supabase) load().catch(() => setItems([])); }, []); // eslint-disable-line react-hooks/exhaustive-deps
  const forget = async (id) => {
    const { error } = await supabase.from('buddy_memories').delete().eq('id', id);
    if (error) { toast(error.message); return; }
    setItems((current) => current.filter((item) => item.id !== id)); toast('Buddy forgot that');
  };
  const addMemory = async (event) => {
    event.preventDefault(); const text = newMemory.trim(); if (!text) return;
    const { data: auth } = await supabase.auth.getUser();
    if (!auth?.user) { toast('Sign in first'); return; }
    const { data, error } = await supabase.from('buddy_memories').insert({ user_id: auth.user.id, category: 'other', memory: text.slice(0, 2000), source: 'user_edit' }).select('id,category,memory').single();
    if (error) { toast(error.message); return; }
    setItems((current) => [...(current || []), data]); setNewMemory(''); toast('Buddy will remember that');
  };
  return <main className={styles.page}>
    <Header title="What Buddy knows" caption="Buddy uses these to personalise answers. Remove anything." back={() => navigate('Buddy')} />
    <section className={styles.memoryList}>
      {items === null && <p className={styles.memoryEmpty}>Loading…</p>}
      {items?.length === 0 && <p className={styles.memoryEmpty}>Nothing yet. Tell Buddy something below, like “I train after work”.</p>}
      {items?.map((item) => <article className={styles.memoryRow} key={item.id}><div><strong>{labels[item.category] || 'Note'}</strong><span>{item.memory}</span></div><button type="button" onClick={() => forget(item.id)}>Forget</button></article>)}
    </section>
    <form className={styles.memoryComposer} onSubmit={addMemory}><input value={newMemory} onChange={(event) => setNewMemory(event.target.value)} aria-label="Tell Buddy something new" placeholder="Tell Buddy something about you" /><button type="submit" aria-label="Save memory"><Plus size={20} /></button></form>
  </main>;
}

function SlipRadar({ navigate, toast }) {
  const [reason, setReason] = useState('');
  const [accepted, setAccepted] = useState(false);
  const reasons = ['Busy', 'Sore', 'Low energy', 'Travel'];
  return <main className={styles.page}>
    <Header title="Buddy" caption="Noticed something" back={() => navigate('Buddy')} />
    <section className={styles.radarHero}><img src={asset('icon_heart.png')} alt="3D heart" /><span>Slip radar</span><h2>You&apos;ve missed 2 MMA sessions</h2><p>Thu and Fri are empty. No guilt. Tell me what&apos;s up and I&apos;ll adjust the week.</p></section>
    <section className={styles.reasonSection}><h3>What&apos;s getting in the way?</h3><div className={styles.reasonChips}>{reasons.map((item) => <button key={item} type="button" aria-pressed={reason === item} onClick={() => setReason(item)} className={reason === item ? styles.reasonSelected : ''}>{item}</button>)}</div></section>
    <section className={styles.planSection}><h3>Buddy&apos;s plan</h3><ol><li><b>1</b><div><strong>Swap Thu to a 20-min home session</strong><small>Shadowbox 3 × 3 min, 60 camera-counted burpees</small></div></li><li><b>2</b><div><strong>Move Fri MMA to Sat 7 AM</strong><small>Ameen trains then too. I&apos;ll ask him.</small></div></li><li><b>3</b><div><strong>Streak stays alive</strong><small>Home sessions count when the camera verifies reps</small></div></li></ol></section>
    <div className={styles.radarActions}><button type="button" className={styles.secondaryButton} onClick={() => navigate('Buddy')}>Talk it through</button><PrimaryButton onClick={() => { setAccepted(true); toast(reason ? `Plan updated for ${reason.toLowerCase()}` : 'Plan accepted'); }}>{accepted ? <><Check size={18} />Plan accepted</> : 'Accept plan'}</PrimaryButton></div>
  </main>;
}

function Progress({ navigate }) {
  return <main className={`${styles.page} ${styles.progressPage}`}>
    <header className={styles.progressHeader}><div><span>Season 1 · Cut to 72 kg</span><h1>Journey</h1></div><span className={styles.levelPill}><Sparkles size={13} />Level 4</span></header>
    <div className={styles.progressLinks}><button type="button" onClick={() => navigate('History')}><Flame size={14} />Streak history</button><button type="button" onClick={() => navigate('Gallery')}><ImageIcon size={14} />Day Cards</button></div>
    <section className={styles.journeyMap}><img src={asset('map.jpg')} alt="Illustrated journey map with milestones" /><span className={styles.mapTag}>You · Day 23</span><span className={`${styles.mapDot} ${styles.mapDotOne}`}>7</span><span className={`${styles.mapDot} ${styles.mapDotTwo}`}>14</span><span className={`${styles.mapDot} ${styles.mapDotThree}`}>23</span><span className={styles.mapDotFour}>30</span></section>
    <button type="button" className={styles.rewardCard} onClick={() => navigate('Gallery')}><span><strong>7 days to the chest</strong><small>Unlocks a new Day Card style</small></span><img src={asset('icon_chest.png')} alt="3D reward chest" /></button>
    <section className={styles.milestones}>{[['First week', 'icon_bolt.png'], ['Early bird', 'icon_clock.png'], ['100 km', 'icon_shoe.png'], ['Month one', 'icon_medal.png']].map(([label, icon]) => <div key={label}><img src={asset(icon)} alt="" /><span>{label}</span></div>)}</section>
    <TabBar navigate={navigate} active="Profile" />
  </main>;
}

const workoutEntries = [
  { title: 'Push day · 58 min', detail: 'Thu 10 Dec · Day Card + 27 reps verified', route: 'SessionLog' },
  { title: 'Legs · 64 min', detail: 'Wed 9 Dec · Squat 90 kg × 5', route: 'SessionLog' },
  { title: 'Pull · 52 min', detail: 'Tue 8 Dec · Battle won vs Rahul', route: 'SessionLog' },
];
const mealEntries = [
  { title: 'Lunch · 32 g protein', detail: 'Thu 10 Dec · Chicken, rice, egg, salad', route: 'Meal' },
  { title: 'Breakfast · 34 g protein', detail: 'Thu 10 Dec · Oats, whey, banana', route: 'Meal' },
  { title: 'Snack · 18 g protein', detail: 'Wed 9 Dec · Greek yogurt', route: 'Meal' },
];
const repEntries = [
  { title: 'Squat sprint · 44 reps', detail: 'Thu 10 Dec · 1st place vs Rahul', route: 'Results' },
  { title: 'Push-ups · 31 reps', detail: 'Mon 7 Dec · 1st place', route: 'Results' },
  { title: 'Burpees · 19 reps', detail: 'Sat 5 Dec · 3rd place', route: 'Results' },
];

function History({ navigate }) {
  const [filter, setFilter] = useState('Workouts');
  const [month, setMonth] = useState(0);
  const offset = month === 0 ? 2 : month < 0 ? 6 : 4;
  const monthLabel = month === 0 ? 'December 2026' : month < 0 ? 'November 2026' : 'January 2027';
  const entries = filter === 'Workouts' ? workoutEntries : filter === 'Meals' ? mealEntries : repEntries;
  const days = [...Array(offset).fill(null), ...Array.from({ length: month === 0 ? 31 : 30 }, (_, index) => index + 1)];
  return <main className={styles.page}>
    <Header title="History" caption={monthLabel} back={() => navigate('Profile')} right={<IconButton label="Pick month" onClick={() => setMonth(month === 1 ? -1 : month + 1)}><CalendarDays size={19} /></IconButton>} />
    <section className={styles.streakHero}><img src={asset('icon_flame.png')} alt="3D flame" /><div><span>Current streak</span><strong>23 <small>days</small></strong></div><i /><div><span>Best streak</span><strong>31 <small>days</small></strong></div></section>
    <div className={styles.filterChips} role="tablist" aria-label="History filter">{['Workouts', 'Meals', 'Reps'].map((item) => <button type="button" role="tab" aria-selected={filter === item} key={item} onClick={() => setFilter(item)} className={filter === item ? styles.filterActive : ''}>{item}</button>)}</div>
    <section className={styles.calendarCard} aria-label={`${monthLabel} activity calendar`}><div className={styles.calendarGrid}>{['M','T','W','T','F','S','S'].map((day, i) => <span className={styles.calendarWeekday} key={`${day}-${i}`}>{day}</span>)}{days.map((day, index) => <span key={`day-${index}`} className={`${styles.calendarDay} ${day && month === 0 && day <= 9 ? styles.dayLogged : ''} ${day === 10 && month === 0 ? styles.dayToday : ''}`}>{day}</span>)}</div><div className={styles.calendarLegend}><span><i className={styles.legendLogged} />Showed up</span><span><i />Missed</span><span><i className={styles.legendToday} />Today</span></div></section>
    <section className={styles.historyEntries} aria-label={`${filter} history`}>{entries.map((entry) => <button type="button" key={entry.title} onClick={() => navigate(entry.route)}><span><strong>{entry.title}</strong><small>{entry.detail}</small></span><ChevronRight size={17} /></button>)}</section>
  </main>;
}

const initialExercises = [
  ['Bench press', '4 × 5', '62.5 kg', true],
  ['Overhead press', '3 × 8', '35 kg'],
  ['Incline DB press', '3 × 10', '22 kg'],
  ['Dips', '3 × 12', 'Bodyweight'],
  ['Triceps pushdown', '3 × 12', '27 kg'],
];

function SessionLog({ navigate, toast }) {
  const [editing, setEditing] = useState(false);
  const [notes, setNotes] = useState('Bench moved fast. Left shoulder a bit tight on OHP, keep 35 next week.');
  const [exercises, setExercises] = useState(initialExercises);
  return <main className={styles.page}>
    <Header title="Push day" caption="Thu 10 Dec · Iron Den" back={() => navigate('History')} right={<IconButton label={editing ? 'Save session' : 'Edit session'} onClick={() => { setEditing(!editing); if (editing) toast('Session updated'); }}><Check size={19} /></IconButton>} />
    <section className={styles.sessionMetrics}><div><span>Duration</span><strong>58 <small>min</small></strong></div><div><span>Volume</span><strong>6.4 <small>t</small></strong></div><div><span>Sets</span><strong>16</strong></div></section>
    <div className={styles.verifiedBadge}><ScanLine size={15} />27 dips counted by camera · form 92%</div>
    <section className={styles.exerciseList}>{exercises.map(([name, sets, weight, pr], index) => <div key={name} className={styles.exerciseRow}><span><strong>{name} {pr && <em>PR</em>}</strong>{editing ? <input aria-label={`${name} sets`} value={sets} onChange={(event) => setExercises(exercises.map((row, i) => i === index ? [row[0], event.target.value, row[2], row[3]] : row))} /> : <small>{sets}</small>}</span>{editing ? <input className={styles.weightEdit} aria-label={`${name} weight`} value={weight} onChange={(event) => setExercises(exercises.map((row, i) => i === index ? [row[0], row[1], event.target.value, row[3]] : row))} /> : <b>{weight}</b>}</div>)}</section>
    <label className={styles.notesBox}><strong>Notes</strong>{editing ? <textarea value={notes} onChange={(event) => setNotes(event.target.value)} /> : <span>{notes}</span>}</label>
    <PrimaryButton className={styles.stickyAction} onClick={() => navigate('DayCard')}>View Day Card</PrimaryButton>
  </main>;
}

function Gallery({ navigate, toast }) {
  const [filter, setFilter] = useState('All');
  const [filtered, setFiltered] = useState(false);
  const visibleCards = useMemo(() => filter === 'All' ? cards : cards.filter((card) => card.workout === filter), [filter]);
  return <main className={styles.page}>
    <Header title="Day Cards" caption="23 cards · December" back={() => navigate('Profile')} right={<IconButton label="Filter" onClick={() => { setFiltered(!filtered); toast(filtered ? 'All day cards' : 'Filter day cards'); }}><Settings2 size={19} /></IconButton>} />
    <div className={styles.filterChips}>{['All', 'Push', 'Legs', 'MMA'].map((item) => <button type="button" key={item} onClick={() => setFilter(item)} className={filter === item ? styles.filterActive : ''}>{item}</button>)}</div>
    <section className={styles.galleryGrid}>{visibleCards.map((card) => <button type="button" key={card.day} className={styles.galleryCard} onClick={() => navigate('Reel')} aria-label={`Day ${card.day} ${card.workout} Day Card`}>
      {card.bg && <img className={styles.galleryBg} src={asset(card.bg)} alt="" />}<img className={styles.galleryAthlete} src={asset('athlete_cutout.png')} alt={`Day ${card.day} check-in`} /><span className={styles.dayLabel}>Day {card.day}</span><span className={styles.workoutLabel}>{card.workout}</span>
    </button>)}</section>
    <section className={styles.reelCta}><div><strong>Your 23-day reel</strong><span>Every card, in order, 18 seconds</span></div><PrimaryButton dark={false} onClick={() => navigate('Reel')}>Make my reel</PrimaryButton></section>
  </main>;
}

function Reel({ navigate, toast }) {
  const [playing, setPlaying] = useState(true);
  const [time, setTime] = useState(13);
  const [track, setTrack] = useState(true);
  useEffect(() => {
    if (!playing) return undefined;
    const timer = window.setInterval(() => setTime((value) => {
      if (value >= 18) { window.clearInterval(timer); setPlaying(false); return 18; }
      return value + 1;
    }), 1000);
    return () => window.clearInterval(timer);
  }, [playing]);
  const formatTime = (value) => `0:${String(value).padStart(2, '0')}`;
  const share = async () => {
    if (navigator.share) { try { await navigator.share({ title: 'My Showup progress reel', text: 'Day 1 → Day 23 · Showup' }); return; } catch (error) { if (error?.name === 'AbortError') return; } }
    toast('Progress reel ready to share');
  };
  return <main className={`${styles.page} ${styles.reelPage}`}>
    <Header title="Progress reel" caption="Day 1 → Day 23" dark back={() => navigate('Gallery')} right={<IconButton label="More" dark onClick={() => toast('Progress reel · 23 days')}><MoreHorizontal size={20} /></IconButton>} />
    <section className={styles.reelFrame}><img className={styles.reelBg} src={asset('bg_violet.jpg')} alt="" /><img className={styles.reelAthlete} src={asset('athlete_cutout.png')} alt="Day 18 check-in" /><strong className={styles.reelDay}>DAY<br />18</strong><span className={styles.reelDate}>5 Dec · Legs</span><button type="button" className={styles.playButton} aria-label={playing ? 'Pause' : 'Play'} onClick={() => { if (time >= 18) setTime(0); setPlaying(!playing); }}>{playing ? <Pause fill="white" /> : <Play fill="white" />}</button><span className={`${styles.playbackGlow} ${playing ? styles.playbackOn : ''}`} /></section>
    <section className={styles.reelTimeline}><input aria-label="Reel playback position" type="range" min="0" max="18" value={time} onChange={(event) => { setTime(Number(event.target.value)); setPlaying(false); }} /><div className={styles.reelTicks} aria-hidden="true">{Array.from({ length: 23 }, (_, i) => <i key={i} className={i < Math.ceil(time / 18 * 23) ? styles.tickDone : ''} />)}</div><div className={styles.timelineLabels}><span>Day 1</span><b>{formatTime(time)} / 0:18</b><span>Day 23</span></div></section>
    <button type="button" className={styles.trackButton} onClick={() => setTrack(!track)}><span className={track ? styles.trackPlaying : ''}><Play size={13} fill="currentColor" /></span>Track: Lift off · 0:18{track ? '' : ' · muted'}</button>
    <div className={styles.shareRow}><PrimaryButton dark={false} onClick={share}>Share to story</PrimaryButton><IconButton label="Export video" dark onClick={() => toast('Reel export prepared')}><ArrowDownToLine size={19} /></IconButton></div>
  </main>;
}

function WeeklyRecap({ navigate, toast }) {
  const share = async () => {
    if (navigator.share) { try { await navigator.share({ title: 'Showup · Week 49', text: 'Best week this season — 6 of 7 days showed up.' }); return; } catch (error) { if (error?.name === 'AbortError') return; } }
    toast('Weekly recap ready to share');
  };
  const metrics = [['Sessions', '6', '/7'], ['Protein days', '5', '/7'], ['Reps counted', '842', ''], ['Battles won', '2', '/3']];
  return <main className={styles.page}>
    <Header title="Week 49" caption="7 – 13 Dec" back={() => navigate('Main')} right={<IconButton label="Share recap" onClick={share}><ArrowUpFromLine size={19} /></IconButton>} />
    <section className={styles.recapHero}><img src={asset('icon_trophy.png')} alt="3D trophy" /><span>Your week</span><h2>Best week<br />this season</h2><p>You showed up 6 of 7 days and beat Rahul twice.</p></section>
    <section className={styles.recapMetrics}>{metrics.map(([label, value, suffix]) => <div key={label}><span>{label}</span><strong>{value}<small>{suffix}</small></strong></div>)}</section>
    <button type="button" className={styles.weekCardLink} onClick={() => navigate('Gallery')}><span className={styles.weekCardArt}><img src={asset('bg_pink.jpg')} alt="" /><img src={asset('athlete_cutout.png')} alt="Day Card of the week" /></span><span><small>Day Card of the week</small><strong>Day 23 · Bench PR</strong><small>14 reactions from Gym Bros</small></span><ChevronRight size={18} /></button>
    <div className={styles.buddyRecap}><span><Sparkles size={16} /></span><p>Protein slipped on Mon and Wed. Next week I&apos;ll remind you at 4 PM on training days.</p></div>
    <PrimaryButton className={styles.stickyAction} onClick={share}>Share recap with crew</PrimaryButton>
  </main>;
}

export function FoodProgressScreen({ screen, navigate, toast }) {
  const [mealItems, setMealItems] = useState([]);
  const [mealLogged, setMealLogged] = useState(null);
  const [mealDishName, setMealDishName] = useState('Lunch');
  const [mealPhoto, setMealPhoto] = useState(null);
  const [mealCalories, setMealCalories] = useState(null);
  const [mealNotes, setMealNotes] = useState('');
  const [mealSaving, setMealSaving] = useState(false);
  const [captureMode, setCaptureMode] = useState('Photo');
  const [flash, setFlash] = useState(false);
  const [memories, setMemories] = useState(memoriesSeed);
  const route = String(screen || '').replace(/\.dc\.html$/i, '').toLowerCase();
  const safeNavigate = (id) => navigate?.(id);
  const safeToast = (message) => toast?.(message);
  const applyMealEstimate = (estimate, photoUrl) => {
    const dishName = typeof estimate.dish_name === 'string' && estimate.dish_name.trim() ? estimate.dish_name.trim() : 'Meal';
    const normalizedItems = (Array.isArray(estimate.items) ? estimate.items : []).flatMap((item) => {
      if (!item || typeof item.name !== 'string' || !item.name.trim()) return [];
      const name = item.name.trim();
      const lowerName = name.toLowerCase();
      const image = /chicken|poultry/.test(lowerName) ? 'meal_chicken.png'
        : /egg/.test(lowerName) ? 'meal_egg.png'
        : /rice|grain|oat/.test(lowerName) ? 'meal_rice.png'
        : /salad|vegetable|greens/.test(lowerName) ? 'meal_salad.png'
        : null;
      return [{
        name,
        portion: typeof item.portion === 'string' ? item.portion.trim().slice(0, 40) : '',
        protein: Math.max(0, Math.round(Number(item.protein_g) || 0)),
        calories: Math.max(0, Math.round(Number(item.calories) || 0)),
        image,
      }];
    });
    const items = normalizedItems.length ? normalizedItems : [{
      name: dishName,
      protein: Math.max(0, Math.round(Number(estimate.protein_g) || 0)),
      calories: Math.max(0, Math.round(Number(estimate.calories) || 0)),
      image: null,
    }];
    setMealItems(items);
    setMealDishName(dishName);
    setMealPhoto(photoUrl);
    setMealCalories(Math.max(0, Math.round(Number(estimate.calories) || 0)));
    setMealNotes(dishName);
    setMealLogged(null);
  };
  const logMeal = async () => {
    if (mealSaving || mealLogged) return;
    setMealSaving(true);
    const eatenAt = new Date();
    const protein = mealItems.reduce((sum, item) => sum + item.protein, 0);
    try {
      const result = await createMealLog({ notes: mealNotes, items: mealItems, eatenAt, photoDataUrl: mealPhoto, fromPhoto: Boolean(mealPhoto) });
      setMealLogged({ eatenAt, items: mealItems, protein, calories: mealCalories, persisted: result.persisted });
      safeToast(result.persisted ? `${result.mealType || 'Meal'} saved.` : 'Sign in to save meals to your account.');
      safeNavigate('Nutrition');
    } catch {
      safeToast('Could not save this meal. Please try again.');
    } finally {
      setMealSaving(false);
    }
  };
  switch (route) {
    case 'mealcapture': return <MealCapture navigate={safeNavigate} toast={safeToast} mode={captureMode} setMode={setCaptureMode} flash={flash} setFlash={setFlash} notes={mealNotes} setNotes={setMealNotes} photoUrl={mealPhoto} onMealEstimate={applyMealEstimate} />;
    case 'meal': if (!mealItems.length && !mealLogged) return <MealCapture navigate={safeNavigate} toast={safeToast} mode={captureMode} setMode={setCaptureMode} flash={flash} setFlash={setFlash} notes={mealNotes} setNotes={setMealNotes} photoUrl={mealPhoto} onMealEstimate={applyMealEstimate} />;
      return <Meal items={mealItems} setItems={setMealItems} navigate={safeNavigate} toast={safeToast} logged={mealLogged} onLog={logMeal} logging={mealSaving} dishName={mealDishName} photoUrl={mealPhoto} estimatedCalories={mealCalories} />;
    case 'nutrition': return <Nutrition navigate={safeNavigate} toast={safeToast} mealLogged={mealLogged} />;
    case 'buddy': return <Buddy navigate={safeNavigate} toast={safeToast} />;
    case 'buddymemory': return <BuddyMemory navigate={safeNavigate} toast={safeToast} memories={memories} setMemories={setMemories} />;
    case 'slipradar': return <SlipRadar navigate={safeNavigate} toast={safeToast} />;
    case 'progress': return <Progress navigate={safeNavigate} />;
    case 'history': return <History navigate={safeNavigate} />;
    case 'sessionlog': return <SessionLog navigate={safeNavigate} toast={safeToast} />;
    case 'gallery': return <Gallery navigate={safeNavigate} toast={safeToast} />;
    case 'reel': return <Reel navigate={safeNavigate} toast={safeToast} />;
    case 'weeklyrecap': return <WeeklyRecap navigate={safeNavigate} toast={safeToast} />;
    default: return <main className={styles.page}><div className={styles.emptyRoute}><strong>Showup</strong><span>Screen not found</span><button type="button" onClick={() => safeNavigate('Progress')}>Open your journey</button></div></main>;
  }
}
