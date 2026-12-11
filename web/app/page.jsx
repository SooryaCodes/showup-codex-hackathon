'use client';

import { useEffect, useRef, useState } from 'react';
import gsap from 'gsap';
import { OnboardingCheckinScreen } from './flows/onboarding-checkin';
import Landing from '../components/landing/Landing';
import { FoodProgressScreen } from './flows/food-progress';
import { SocialProfileScreen } from './flows/social-profile';
import { signIn as signInWithPassword, signOut as signOutFromSupabase, signUp as signUpWithPassword } from './actions/auth';
import { createSupabaseBrowserClient } from '../lib/supabase/client';
import {
  ArrowUpFromLine, Camera, Check, ChevronRight, CircleUserRound, Clock3,
  House, Plus, SlidersHorizontal, UsersRound, X, Zap,
} from 'lucide-react';

const modes = ['Squats', 'Push-ups', 'Jumping jacks'];
const players = [
  { initial: 'S', name: 'You', camera: 'Body found', status: 'Ready' },
  { initial: 'R', name: 'Rahul', camera: 'Body found', status: 'Ready' },
  { initial: 'A', name: 'Ameen', camera: 'Body found', status: 'Ready' },
  { initial: 'J', name: 'Judge 1', camera: 'Step back', status: 'Joining' },
];
const challenges = [
  { name: '100 push-ups this week', meta: 'Crew · 64/100', progress: 64 },
  { name: '7-day plank streak', meta: 'You · 4/7 days', progress: 57 },
  { name: 'Morning 20 squats', meta: 'Before 9 AM · 0/20', progress: 0 },
];
const recentBattles = [
  { day: 'Yesterday', place: '2nd', detail: 'Squats · 48' },
  { day: 'Mon', place: '1st', detail: 'Push-ups · 31' },
  { day: 'Sat', place: '3rd', detail: 'Burpees · 19' },
];
const rankings = [
  { place: '1', name: 'You', reps: 44, form: '92%' },
  { place: '2', name: 'Rahul', reps: 42, form: '88%' },
  { place: '3', name: 'Ameen', reps: 36, form: '90%' },
  { place: '4', name: 'Judge 1', reps: 29, form: '81%' },
];
const flow3Routes = { hub: 'hub', royalehub: 'hub', lobby: 'lobby', countdown: 'countdown', battle: 'battle', results: 'results', challengedetail: 'challengeDetail', history: 'history', battlehistory: 'history' };
const onboardingRoutes = new Set(['Onboarding', 'SignIn', 'Setup', 'Calibrate', 'JoinCrew', 'Main', 'Camera', 'RepVerify', 'DayCard', 'Posted', 'Notifications']);
const foodRoutes = new Set(['MealCapture', 'Meal', 'Nutrition', 'Buddy', 'BuddyMemory', 'SlipRadar', 'Progress', 'History', 'SessionLog', 'Gallery', 'Reel', 'WeeklyRecap']);
const socialRoutes = new Set(['Crew', 'CrewFeed', 'CrewChat', 'SessionPlan', 'Members', 'MemberProfile', 'Pact', 'Leaderboard', 'CreateCrew', 'Discover', 'ActivityDetail', 'HostActivity', 'Profile', 'Paywall', 'Settings']);
const routeNames = Object.fromEntries([...onboardingRoutes, ...foodRoutes, ...socialRoutes].map((name) => [name.toLowerCase(), name]));

function RoundButton({ label, onClick, inverse = false, dark = false }) {
  const Icon = label === 'history' ? Clock3 : label === 'close' ? X : label === 'settings' ? SlidersHorizontal : label === 'share' ? ArrowUpFromLine : PlayMark;
  return <button className={`round-icon${inverse || dark ? ' inverse' : ''}`} type="button" aria-label={label === 'history' ? 'Battle history' : label === 'close' ? 'Go back' : label === 'settings' ? 'Battle settings' : label === 'share' ? 'Share results' : 'Start challenge'} onClick={onClick}><Icon size={19} strokeWidth={1.8} /></button>;
}

function PlayMark({ size = 19, ...props }) { return <span className="play-mark" aria-hidden="true"><svg width={size} height={size} viewBox="0 0 24 24" fill="none" {...props}><path d="m9 5 10 7-10 7V5Z" fill="currentColor" /></svg></span>; }

function ActionButton({ children, className = '', onClick, type = 'button' }) {
  return <button className={`button ${className}`} type={type} onClick={onClick}>{children}</button>;
}

function AuthDialog({ request, onClose, onSuccess }) {
  const [mode, setMode] = useState('signIn');
  const [email, setEmail] = useState(request.email || '');
  const [displayName, setDisplayName] = useState('');
  const [password, setPassword] = useState('');
  const [error, setError] = useState('');
  const [notice, setNotice] = useState('');
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    setEmail(request.email || ''); setPassword(''); setError(''); setNotice(''); setMode('signIn');
  }, [request.email]);

  const submit = async (event) => {
    event.preventDefault(); setBusy(true); setError(''); setNotice('');
    try {
      const form = new FormData();
      form.set('email', email); form.set('password', password); form.set('display_name', displayName);
      const result = mode === 'signIn' ? await signInWithPassword(form) : await signUpWithPassword(form);
      if (!result?.ok) { setError(result?.message || 'Could not complete sign-in. Try again.'); return; }
      if (result.requiresEmailConfirmation) { setNotice(result.message || 'Check your email to confirm your account.'); return; }
      onSuccess(result.user);
    } catch (cause) {
      setError(cause?.message || 'Could not reach Showup. Check your connection and try again.');
    } finally { setBusy(false); }
  };

  return <div className="auth-overlay" role="presentation" onMouseDown={(event) => { if (event.target === event.currentTarget) onClose(); }}>
    <section className="auth-dialog" role="dialog" aria-modal="true" aria-labelledby="auth-title">
      <div className="auth-dialog-top"><span className="auth-mark">s</span><button type="button" aria-label="Close sign in" onClick={onClose}>×</button></div>
      <span className="auth-eyebrow">YOUR SHOWUP ACCOUNT</span>
      <h2 id="auth-title">{mode === 'signIn' ? 'Welcome back.' : 'Start showing up.'}</h2>
      <p>Save your streak, Day Cards, meal logs and crew progress across devices.</p>
      <form onSubmit={submit}>
        {mode === 'signUp' && <label>Name<input autoComplete="name" value={displayName} onChange={(event) => setDisplayName(event.target.value)} placeholder="Your name" maxLength={80} /></label>}
        <label>Email<input type="email" autoComplete="email" value={email} onChange={(event) => setEmail(event.target.value)} placeholder="you@example.com" required /></label>
        <label>Password<input type="password" autoComplete={mode === 'signIn' ? 'current-password' : 'new-password'} value={password} onChange={(event) => setPassword(event.target.value)} placeholder={mode === 'signUp' ? 'At least 8 characters' : 'Your password'} minLength={mode === 'signUp' ? 8 : 1} required /></label>
        {error && <div className="auth-message error" role="alert">{error}</div>}
        {notice && <div className="auth-message" role="status">{notice}</div>}
        <button className="auth-submit" type="submit" disabled={busy}>{busy ? 'Connecting…' : mode === 'signIn' ? 'Sign in securely' : 'Create account'}</button>
      </form>
      <button className="auth-switch" type="button" onClick={() => { setMode(mode === 'signIn' ? 'signUp' : 'signIn'); setError(''); setNotice(''); }}>
        {mode === 'signIn' ? 'New to Showup? Create an account' : 'Already have an account? Sign in'}
      </button>
      <small>Phone and Apple sign-in need provider setup in Supabase. Email and password are ready.</small>
    </section>
  </div>;
}

function QrPattern() {
  const cells = Array.from({ length: 441 }, (_, index) => {
    const row = Math.floor(index / 21); const col = index % 21;
    const finder = (r0, c0) => {
      const y = row - r0; const x = col - c0;
      if (y < 0 || x < 0 || y > 6 || x > 6) return null;
      return y === 0 || y === 6 || x === 0 || x === 6 || (y >= 2 && y <= 4 && x >= 2 && x <= 4);
    };
    const dark = finder(0, 0) ?? finder(0, 14) ?? finder(14, 0) ?? ((row * 7 + col * 13) % 5 < 2);
    return <i key={index} className={dark ? 'on' : ''} />;
  });
  return <div className="qr" role="img" aria-label="QR code to join battle">{cells}</div>;
}

function TabBar({ onNavigate, active = 'Royale' }) {
  const tabs = [
    { name: 'Today', icon: House }, { name: 'Royale', icon: Zap },
    { name: 'Check in', icon: Plus, check: true }, { name: 'Crew', icon: UsersRound },
    { name: 'Profile', icon: CircleUserRound },
  ];
  return <nav className="tabbar" aria-label="Main navigation">
    {tabs.map(({ name, icon: Icon, check }) => <button key={name} className={`tab${name === active ? ' active' : ''}${check ? ' check' : ''}`} type="button" aria-label={name} aria-current={name === active ? 'page' : undefined} onClick={() => onNavigate(name)}><Icon size={20} strokeWidth={1.8} /></button>)}
  </nav>;
}

function Hub({ navigate, toast }) {
  return <div className="page view-hub">
    <header className="top">
      <div className="top-copy"><span className="overline">Camera-counted reps only</span><h1>Rep Royale</h1></div>
      <RoundButton label="history" onClick={() => navigate('history')} />
    </header>
    <section className="hero">
      <img className="hero-trophy" src="/assets/icon_trophy.png" alt="" />
      <div className="hero-copy"><span className="meta">Live · up to 8 players</span><strong className="hero-title">Battle your crew live</strong><span className="hero-desc">Everyone props a phone up. The camera counts every rep.</span></div>
      <div className="button-row">
        <ActionButton className="light flex" onClick={() => navigate('lobby')}><i className="dot" />Start battle</ActionButton>
        <ActionButton className="outline flex" onClick={() => navigate('lobby')}>Join with code</ActionButton>
      </div>
    </section>
    <section className="box">
      <button className="box-copy challenge-open" type="button" onClick={() => navigate('challengeDetail')}><span className="hint">Today&apos;s challenge · ends 11:59 PM</span><b>60-second squat sprint</b><span className="hint">Your best <b>42</b> · Crew best <b>51</b> (Rahul)</span></button>
      <RoundButton label="play" dark onClick={() => navigate('countdown')} />
    </section>
    <div className="section-heading"><h2>Small challenges</h2><span className="small">3 active</span></div>
    <section className="progress-list" aria-label="Small challenges">
      {challenges.map((challenge) => <button className="challenge" key={challenge.name} type="button" onClick={() => navigate('challengeDetail')}><div className="challenge-head"><span>{challenge.name}</span><span className="hint">{challenge.meta}</span></div><div className="bar"><i style={{ width: `${challenge.progress}%` }} /></div></button>)}
    </section>
    <section className="recent" aria-label="Recent battles">
      {recentBattles.map((battle) => <div className="recent-card" key={battle.day}><span className="hint">{battle.day}</span><strong className="recent-place">{battle.place}</strong><span className="hint">{battle.detail}</span></div>)}
    </section>
    <TabBar onNavigate={(name) => navigate(({ Today: 'Main', Royale: 'hub', 'Check in': 'Camera', Crew: 'Crew', Profile: 'Profile' })[name])} />
  </div>;
}

const challengeMembers = [
  { initial: 'R', name: 'Rahul', reps: 22 },
  { initial: 'S', name: 'You', reps: 18 },
  { initial: 'A', name: 'Ameen', reps: 14 },
  { initial: 'N', name: 'Nikhil', reps: 10 },
  { initial: 'J', name: 'Arjun', reps: 0 },
];

function ChallengeDetail({ navigate, toast }) {
  return <div className="page view-challenge-detail">
    <header className="top"><RoundButton label="close" onClick={() => navigate('hub')} /><b>Crew challenge</b><RoundButton label="share" onClick={() => toast('Challenge link copied')} /></header>
    <section className="challenge-progress-hero">
      <div className="challenge-meta"><span>Gym Bros · this week</span><span><Clock3 size={13} />Ends Sun, 11:59 PM</span></div>
      <h1>100 push-ups this week</h1>
      <div className="challenge-count"><strong>64</strong><span>/ 100 reps</span></div>
      <div className="bar"><i style={{ width: '64%' }} /></div>
      <span className="hint">36 to go · about 7 each if everyone does one set</span>
    </section>
    <div className="section-heading"><h2>Who&apos;s carrying</h2><span className="small">Reps counted by camera</span></div>
    <section className="challenge-members" aria-label="Crew challenge progress">
      {challengeMembers.map((member) => <div className="challenge-member" key={member.name}>
        <span className={`avatar${member.name === 'You' ? ' you' : ''}`}>{member.initial}</span><b>{member.name}</b>
        <span className="bar"><i style={{ width: `${Math.round(member.reps / 30 * 100)}%`, background: member.name === 'You' ? 'var(--violet)' : 'var(--ink)' }} /></span>
        <strong>{member.reps}</strong>
      </div>)}
    </section>
    <section className="rules-card"><b>Rules</b><span><Check size={16} />Only reps the camera sees count. Chest close to the floor, arms locked at the top.</span><span><Check size={16} />Any number of sets, any time before Sunday night.</span></section>
    <div className="challenge-actions"><ActionButton className="flex" onClick={() => navigate('countdown')}><i className="dot" />Do 10 now</ActionButton><ActionButton className="secondary" onClick={() => toast('Nudge sent to your crew')}>Nudge crew</ActionButton></div>
  </div>;
}

const battleHistoryRows = [
  { place: '2nd', exercise: 'Squats · 60s', when: 'Today · vs Ameen 51', reps: 47, kind: 'Squats', win: false },
  { place: '2nd', exercise: 'Push-ups · 60s', when: 'Tue · vs Rahul 38', reps: 35, kind: 'Push-ups', win: false },
  { place: '1st', exercise: 'Squats · 60s', when: 'Sun · vs Rahul 49', reps: 52, kind: 'Squats', win: true },
  { place: '3rd', exercise: 'Burpees · 45s', when: 'Fri · vs Ameen 18', reps: 14, kind: 'Burpees', win: false },
  { place: '1st', exercise: 'Squats · 60s', when: 'Wed · vs Arjun 41', reps: 44, kind: 'Squats', win: true },
  { place: '1st', exercise: 'Push-ups · 30s', when: 'Mon · vs Nikhil 20', reps: 24, kind: 'Push-ups', win: true },
];

function BattleHistory({ navigate, toast }) {
  const [filter, setFilter] = useState('All');
  const filters = ['All', 'Wins', 'Squats', 'Push-ups'];
  const rows = battleHistoryRows.filter((row) => filter === 'All' || (filter === 'Wins' ? row.win : row.kind === filter));
  return <div className="page view-history">
    <header className="top"><RoundButton label="close" onClick={() => navigate('hub')} /><span className="history-title"><b>Battle history</b><small>Rep Royale · Season 1</small></span><span className="history-spacer" /></header>
    <section className="season-card"><img src="/assets/icon_medal.png" alt="" /><span className="hint">Season rank</span><strong>Silver II</strong><span className="hint">11 battles · 3 wins · best 52 squats</span><div className="season-progress"><span><span>To Gold I</span><span>140 / 200 pts</span></span><div className="bar"><i style={{ width: '70%' }} /></div></div></section>
    <div className="history-filters" role="group" aria-label="Filter battle history">{filters.map((item) => <button key={item} className={filter === item ? 'selected' : ''} type="button" aria-pressed={filter === item} onClick={() => setFilter(item)}>{item}</button>)}</div>
    <section className="history-rows" aria-label="Past battles">{rows.map((row, index) => <article className="history-row" key={`${row.when}-${row.exercise}`}><span className={`history-place${row.win ? ' won' : ''}`}>{row.place}</span><span className="history-info"><b>{row.exercise}</b><small>{row.when}</small></span><span className="history-score"><b>{row.reps}</b><small>reps</small></span><button className="rematch" type="button" aria-label={`Rematch ${row.exercise}`} onClick={() => navigate('lobby')}><svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.75" strokeLinecap="round" strokeLinejoin="round"><path d="M4 12a8 8 0 0 1 14-5.3M20 12a8 8 0 0 1-14 5.3"/><path d="M18 3v4h-4M6 21v-4h4"/></svg></button></article>)}</section>
    {rows.length === 0 && <p className="history-empty">No battles match this filter yet.</p>}
    <TabBar onNavigate={(name) => navigate(({ Today: 'Main', Royale: 'hub', 'Check in': 'Camera', Crew: 'Crew', Profile: 'Profile' })[name])} />
  </div>;
}

function Lobby({ mode, setMode, navigate }) {
  return <div className="page view-lobby">
    <header className="top"><RoundButton label="close" onClick={() => navigate('hub')} /><b className="lobby-open"><i className="dot" />Lobby open</b><RoundButton label="settings" onClick={() => {}} /></header>
    <div className="modes" role="group" aria-label="Choose exercise">{modes.map((item) => <button key={item} className={`mode${mode === item ? ' selected' : ''}`} type="button" aria-pressed={mode === item} onClick={() => setMode(item)}>{item}</button>)}</div>
    <section className="qr-card"><span className="hint">{mode} · 60 seconds · most reps wins</span><QrPattern /><span className="hint">Scan, or enter code</span><strong className="code">KX7Q</strong></section>
    <div className="section-heading"><h2>Players</h2><span className="small">4 joined · 3 ready</span></div>
    <section className="players" aria-label="Players in lobby">{players.map((player) => <div className="player" key={player.name}><span className={`avatar${player.name === 'You' ? ' you' : ''}`}>{player.initial}</span><span>{player.name}</span><span className="spacer" /><span className="hint camera-status"><Camera size={13} />{player.camera}</span><span className={`pill${player.status === 'Joining' ? ' wait' : ''}`}>{player.status}</span></div>)}</section>
    <div className="bottom-action"><span className="hint">Prop your phone 2 m away so your whole body is in frame</span><ActionButton className="full" onClick={() => navigate('countdown')}><i className="dot" />Start battle</ActionButton></div>
  </div>;
}

function StageHeader({ mode, onBack }) {
  return <div className="stage-top"><RoundButton label="close" inverse onClick={onBack} /><span className="stage-title">{mode} · 60 s</span><span className="stage-title"><i className="dot" />4/4 ready</span></div>;
}

function Countdown({ mode, count, countRef, navigate }) {
  return <section className="stage" aria-label="Battle countdown">
    <img className="stage-bg" src="/assets/athlete_cutout.png" alt="" /><div className="stage-scrim" />
    <StageHeader mode={mode} onBack={() => navigate('lobby')} />
    <div className="countdown"><small>Battle starts in</small><strong ref={countRef} key={count}>{count}</strong></div>
    <img className="skeleton" src="/assets/athlete_cutout.png" alt="" />
    <div className="stage-bottom"><span className="button light"><Check size={16} strokeWidth={2.2} />Full body in frame — hold still</span><ActionButton onClick={() => navigate('battle')}>Skip countdown</ActionButton></div>
  </section>;
}

function Battle({ mode, reps, seconds, repsRef, navigate }) {
  return <section className="stage" aria-label="Live battle">
    <img className="stage-bg" src="/assets/athlete_cutout.png" alt="" /><div className="stage-scrim" />
    <div className="live-stats"><span className="small live-label"><span className="live-dot" />LIVE · {mode.toUpperCase()}</span><div className="live-count" ref={repsRef}>{reps}</div><span className="pace">reps · great pace</span></div>
    <div className="timer" aria-label={`${seconds} seconds remaining`}>0:{String(seconds).padStart(2, '0')}</div>
    <img className="skeleton" src="/assets/athlete_cutout.png" alt="" />
    <section className="leaderboard" aria-label="Leaderboard"><div className="top"><span className="hint">Leaderboard</span><span className="hint">Place · rep</span></div>
      {[{ place: '1', name: 'You', reps }, { place: '2', name: 'Rahul', reps: 26 }, { place: '3', name: 'Ameen', reps: 21 }, { place: '4', name: 'Judge 1', reps: 17 }].map((row) => <div className={`rank${row.name === 'You' ? ' you' : ''}`} key={row.name}><span>{row.place}</span><span className="spacer">{row.name}</span><span>{row.reps}</span></div>)}
      <ActionButton className="end-battle" onClick={() => navigate('results')}>End battle</ActionButton>
    </section>
  </section>;
}

function Results({ mode, navigate, toast }) {
  return <div className="page view-results">
    <header className="top"><RoundButton label="close" onClick={() => navigate('hub')} /><b>{mode} · 60 s</b><RoundButton label="share" onClick={() => toast('Results ready to share')} /></header>
    <section className="result-hero"><img className="crown" src="/assets/icon_crown.png" alt="" /><span className="hint">Winner</span><div className="winner-line"><strong className="winner">You</strong><span className="small">beat Rahul by 2 reps</span></div>
      <div className="metrics"><div className="metric"><span className="hint">Reps</span><b>44</b></div><div className="metric"><span className="hint">Best 10 s</span><b>9</b></div><div className="metric"><span className="hint">Form</span><b>92<span className="unit">%</span></b></div></div><span className="hint">2 reps didn&apos;t count: not deep enough</span>
    </section>
    <section className="board" aria-label="Battle results">{rankings.map((row) => <div className="rank" key={row.name}><span>{row.place}</span><span className="spacer">{row.name}</span><span className="hint">Form {row.form}</span><strong className="num">{row.reps}</strong></div>)}</section>
    <button className="daycard-link" type="button" onClick={() => navigate('DayCard')}><img src="/assets/bg_pink.jpg" alt="" /><span><b>Your Day Card is ready</b><br /><span className="hint">Day 24 · Battle win · 44 {mode.toLowerCase()}</span></span><span className="spacer" /><ChevronRight size={19} /></button>
    <div className="result-actions"><ActionButton className="flex" onClick={() => navigate('lobby')}><i className="dot" />Rematch</ActionButton><ActionButton className="flex secondary" onClick={() => toast('Posted to crew')}>Post to crew</ActionButton></div>
  </div>;
}

export default function Home() {
  const [screen, setScreen] = useState('boot');
  const [mode, setMode] = useState(modes[0]);
  const [seconds, setSeconds] = useState(60);
  const [reps, setReps] = useState(27);
  const [count, setCount] = useState(3);
  const [toastMessage, setToastMessage] = useState('');
  const [authRequest, setAuthRequest] = useState(null);
  const [authUser, setAuthUser] = useState(null);
  const viewRef = useRef(null);
  const countRef = useRef(null);
  const repsRef = useRef(null);
  const toastTimeout = useRef(null);
  const reducedMotion = useRef(false);

  useEffect(() => {
    const query = window.matchMedia('(prefers-reduced-motion: reduce)');
    reducedMotion.current = query.matches;
    const onChange = (event) => { reducedMotion.current = event.matches; };
    query.addEventListener('change', onChange);
    return () => query.removeEventListener('change', onChange);
  }, []);

  useEffect(() => {
    const supabase = createSupabaseBrowserClient();
    if (!supabase) return undefined;
    let active = true;
    supabase.auth.getUser().then(({ data, error }) => {
      if (active && !error) setAuthUser(data.user ? { id: data.user.id, email: data.user.email ?? null } : null);
    }).catch(() => {});
    const { data: { subscription } } = supabase.auth.onAuthStateChange((_event, session) => {
      if (active) setAuthUser(session?.user ? { id: session.user.id, email: session.user.email ?? null } : null);
    });
    return () => { active = false; subscription.unsubscribe(); };
  }, []);

  useEffect(() => {
    if (reducedMotion.current || !viewRef.current) return;
    gsap.fromTo(viewRef.current, { opacity: 0.4 }, { opacity: 1, duration: 0.14, ease: 'power1.out', clearProps: 'opacity' });
  }, [screen]);

  useEffect(() => {
    if (screen !== 'countdown') return undefined;
    setCount(3);
    let value = 3;
    const interval = window.setInterval(() => {
      value -= 1;
      if (value <= 0) { window.clearInterval(interval); setScreen('battle'); setSeconds(60); setReps(27); return; }
      setCount(value);
    }, 1000);
    return () => window.clearInterval(interval);
  }, [screen]);

  useEffect(() => {
    if (screen !== 'battle') return undefined;
    setSeconds(60);
    let elapsed = 0;
    const interval = window.setInterval(() => {
      elapsed += 1;
      setSeconds(Math.max(60 - elapsed, 0));
      if (elapsed % 4 === 0) setReps((current) => current + 1);
      if (elapsed >= 60) { window.clearInterval(interval); setScreen('results'); }
    }, 1000);
    return () => window.clearInterval(interval);
  }, [screen]);

  useEffect(() => {
    if (!repsRef.current || screen !== 'battle' || reducedMotion.current) return;
    gsap.fromTo(repsRef.current, { scale: 0.96, opacity: 0.72 }, { scale: 1, opacity: 1, duration: 0.16, ease: 'power2.out', clearProps: 'transform,opacity' });
  }, [reps, screen]);

  useEffect(() => {
    if (!countRef.current || screen !== 'countdown' || reducedMotion.current) return;
    gsap.fromTo(countRef.current, { scale: 0.92, opacity: 0.6 }, { scale: 1, opacity: 1, duration: 0.24, ease: 'power2.out', clearProps: 'transform,opacity' });
  }, [count, screen]);

  useEffect(() => () => window.clearTimeout(toastTimeout.current), []);

  const toast = (message) => {
    setToastMessage(message);
    window.clearTimeout(toastTimeout.current);
    toastTimeout.current = window.setTimeout(() => setToastMessage(''), 1900);
  };
  const resolve = (next) => {
    const key = String(next || '').replace(/\.dc\.html$/i, '').replace(/[^a-z0-9]/gi, '').toLowerCase();
    return flow3Routes[key] || routeNames[key] || next;
  };
  const navigate = (next) => {
    const route = resolve(next);
    // Rep Royale lives on its own real-time pages.
    if (['hub', 'lobby', 'countdown', 'battle', 'results', 'challengeDetail', 'history'].includes(route)) {
      window.location.assign(route === 'history' ? '/battle?tab=history' : route === 'lobby' ? '/battle?start=1' : '/battle');
      return;
    }
    // Screens that have a full, data-backed page of their own.
    const pages = { Nutrition: '/meals', Progress: '/journey', History: '/journey?streak=1', Gallery: '/journey', Reel: '/journey?reel=1', WeeklyRecap: '/journey', SessionLog: '/journey', SlipRadar: '/#Buddy', DayCard: '/daycard', Posted: '/daycard', Notifications: '/#CrewFeed' };
    if (pages[route]) {
      if (pages[route].startsWith('/#')) { window.location.hash = pages[route].slice(2); return; }
      window.location.assign(pages[route]); return;
    }
    if (window.location.hash.slice(1) !== route) window.history.pushState(null, '', `#${route}`);
    window.dispatchEvent(new Event('showup:route'));
    setScreen(route);
    window.scrollTo({ top: 0 });
  };
  useEffect(() => {
    const fromHash = () => { const h = decodeURIComponent(window.location.hash.slice(1)); if (h && (routeNames[h.toLowerCase()])) setScreen(routeNames[h.toLowerCase()]); };
    const onPop = () => { fromHash(); window.dispatchEvent(new Event('showup:route')); };
    const h = decodeURIComponent(window.location.hash.slice(1));
    const moved = { nutrition: '/meals', progress: '/journey', history: '/journey', gallery: '/journey', reel: '/journey', weeklyrecap: '/journey', sessionlog: '/journey', daycard: '/daycard' };
    if (moved[h.toLowerCase()]) { window.location.replace(moved[h.toLowerCase()]); return undefined; }
    if (h && routeNames[h.toLowerCase()]) setScreen(routeNames[h.toLowerCase()]);
    else {
      const supabase = createSupabaseBrowserClient();
      const start = (signedIn) => { if (!signedIn) { setScreen('landing'); return; } window.history.replaceState(null, '', '#Main'); window.dispatchEvent(new Event('showup:route')); setScreen('Main'); };
      if (supabase) supabase.auth.getUser().then(({ data }) => start(!!data?.user)).catch(() => start(false)); else start(false);
    }
    window.addEventListener('popstate', onPop);
    window.addEventListener('hashchange', onPop);
    return () => { window.removeEventListener('popstate', onPop); window.removeEventListener('hashchange', onPop); };
  }, []);

  const handleAuth = (request) => {
    if (request?.provider === 'email' && request.email) { setAuthRequest({ email: request.email }); return; }
    if (request?.provider === 'phone') { toast('Phone sign-in needs an SMS provider configured for this Supabase project. Use email for now.'); return; }
    toast('Apple sign-in needs the Apple provider and app credentials configured in Supabase. Use email for now.');
  };

  const finishAuth = (user) => {
    setAuthUser(user || null); setAuthRequest(null); toast('You’re signed in. Your Showup account is ready.'); navigate('Main');
  };

  const handleSignOut = async () => {
    const result = await signOutFromSupabase();
    if (!result?.ok) { toast(result?.message || 'Could not sign out.'); return; }
    setAuthUser(null); navigate('Onboarding'); toast('You’re signed out.');
  };

  if (screen === 'landing') return <Landing />;

  return <main id="app" aria-live="polite">
    <section className="device">
      <div ref={viewRef} className={`screen-view ${screen === 'countdown' || screen === 'battle' ? 'stage-view' : ''}`}>
        {screen === 'hub' && <Hub navigate={navigate} toast={toast} />}
        {screen === 'challengeDetail' && <ChallengeDetail navigate={navigate} toast={toast} />}
        {screen === 'history' && <BattleHistory navigate={navigate} toast={toast} />}
        {screen === 'lobby' && <Lobby mode={mode} setMode={setMode} navigate={navigate} />}
        {screen === 'countdown' && <Countdown mode={mode} count={count} countRef={countRef} navigate={navigate} />}
        {screen === 'battle' && <Battle mode={mode} reps={reps} seconds={seconds} repsRef={repsRef} navigate={navigate} />}
        {screen === 'results' && <Results mode={mode} navigate={navigate} toast={toast} />}
        {onboardingRoutes.has(screen) && <OnboardingCheckinScreen screen={screen} navigate={navigate} toast={toast} onAuth={handleAuth} />}
        {foodRoutes.has(screen) && <FoodProgressScreen screen={screen} navigate={navigate} toast={toast} />}
        {socialRoutes.has(screen) && <SocialProfileScreen screen={screen} navigate={navigate} toast={toast} user={authUser} onSignOut={handleSignOut} />}
      </div>
      {authRequest && <AuthDialog request={authRequest} onClose={() => setAuthRequest(null)} onSuccess={finishAuth} />}
      {toastMessage && <div className="toast" role="status">{toastMessage}</div>}
    </section>
  </main>;
}
