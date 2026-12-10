'use client';

import { useEffect, useRef, useState } from 'react';
import Link from 'next/link';
import {
  ArrowLeft, ArrowRight, Bell, Check, CheckCircle2, ChevronRight, Clock3,
  Flame, Heart, House, ImageDown, LockKeyhole, Mail, MoreHorizontal,
  Plus, RotateCw, ScanLine, Settings2, Share2, ShieldCheck, Smartphone,
  Sparkles, Timer, Trophy, Users, X, Zap,
} from 'lucide-react';
import styles from './onboarding-checkin.module.css';
import { createSupabaseBrowserClient } from '../../lib/supabase/client';
import { saveDailyCheckin, saveOnboardingProfile } from '../../lib/journey';
import { getDailyQuote } from '../../lib/quotes';
import { useTodayData } from '../../lib/today/data';
import PoseCamera from '../../components/PoseCamera';

const asset = (name) => '/assets/' + name;
const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const activities = ['Push', 'Pull', 'Legs', 'Rest', 'MMA', 'Run', 'Rest'];
const activityCycle = ['Push', 'Pull', 'Legs', 'MMA', 'Run', 'Rest'];
const activityColors = { Push: '#5B3BFF', Pull: '#5B3BFF', Legs: '#5B3BFF', MMA: '#D36BFF', Run: '#5EA8FF', Rest: '#BDBDBD' };

function IconButton({ label, children, onClick, dark = false, className = '' }) {
  return <button type="button" aria-label={label} onClick={onClick} className={[styles.iconButton, dark ? styles.iconButtonDark : '', className].filter(Boolean).join(' ')}>{children}</button>;
}

function BackButton({ to, navigate, dark = false, label = 'Back' }) {
  return <IconButton label={label} dark={dark} onClick={() => navigate(to)}><ArrowLeft size={19} strokeWidth={1.8} aria-hidden="true" /></IconButton>;
}

function Progress({ step }) {
  return <div className={styles.progress} role="img" aria-label={'Step ' + step + ' of 4'}>{[1, 2, 3, 4].map((n) => <span key={n} className={n <= step ? styles.progressDone : ''} />)}</div>;
}

function Heading({ title, detail, centered = false }) {
  return <div className={[styles.heading, centered ? styles.centered : ''].filter(Boolean).join(' ')}><h1>{title}</h1>{detail && <p>{detail}</p>}</div>;
}

function PrimaryButton({ children, onClick, light = false, disabled = false, className = '', type = 'button' }) {
  return <button type={type} disabled={disabled} onClick={onClick} className={[styles.primaryButton, light ? styles.lightButton : '', disabled ? styles.disabledButton : '', className].filter(Boolean).join(' ')}>{children}</button>;
}

function Header({ back, navigate, title, detail, dark = false, right, backLabel = 'Back' }) {
  return <header className={[styles.header, dark ? styles.headerDark : ''].filter(Boolean).join(' ')}>
    {back ? <BackButton to={back} navigate={navigate} dark={dark} label={backLabel} /> : <span className={styles.headerSpacer} />}
    <div className={styles.headerTitle}>{title && <h1>{title}</h1>}{detail && <span>{detail}</span>}</div>
    {right || <span className={styles.headerSpacer} />}
  </header>;
}

export function OnboardingCheckinScreen({ screen = 'Onboarding', navigate = () => {}, toast, onAuth }) {
  const [goal, setGoal] = useState('Cut');
  const [plan, setPlan] = useState(activities);
  const [protein, setProtein] = useState(130);
  const [code, setCode] = useState('GYMBROS-24');
  const [reps, setReps] = useState(0);
  const [cardStyle, setCardStyle] = useState('poster');
  const [cameraStyle, setCameraStyle] = useState('poster');
  const [cameraSide, setCameraSide] = useState('1×');
  const [timerOn, setTimerOn] = useState(true);
  const [authMethod, setAuthMethod] = useState(null);
  const [authValue, setAuthValue] = useState('');
  const [authError, setAuthError] = useState('');
  const [localNotice, setLocalNotice] = useState('');
  const [checkinSaving, setCheckinSaving] = useState(false);

  const notify = (message) => {
    setLocalNotice(message);
    if (typeof toast === 'function') toast(message);
    if (typeof window !== 'undefined') {
      window.clearTimeout(window.__showupFlowToast);
      window.__showupFlowToast = window.setTimeout(() => setLocalNotice(''), 3200);
    }
  };
  const go = (id) => navigate(id);
  const auth = (form) => {
    if (typeof onAuth === 'function') onAuth(form);
    else notify('Authentication is not connected yet. Your details were not sent.');
  };
  const completeCheckin = async () => {
    if (checkinSaving) return;
    setCheckinSaving(true);
    try {
      let photoDataUrl = '';
      try { photoDataUrl = window.localStorage.getItem('showupDayCardPhoto') || window.sessionStorage.getItem('showupDayCardPhoto') || ''; } catch { /* Photo can be added again later. */ }
      const result = await saveDailyCheckin({ photoDataUrl });
      if (!result.persisted) notify('Check-in saved in this demo. Sign in to sync it.');
      else if (result.photoSaved) notify('Workout check-in and photo saved.');
      else notify('Workout check-in saved. Add a photo next time to grow your gallery.');
      try { window.localStorage.removeItem('showupDayCardPhoto'); window.sessionStorage.removeItem('showupDayCardPhoto'); } catch { /* The saved copy is already in Showup. */ }
    } catch {
      notify('Could not sync your check-in. You can keep going and try again later.');
    } finally {
      setCheckinSaving(false);
      go('DayCard');
    }
  };
  const submitAuth = (event) => {
    event.preventDefault();
    const value = authValue.trim();
    if (authMethod === 'email') {
      if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value)) { setAuthError('Enter a valid email address.'); return; }
      setAuthError(''); auth({ provider: 'email', email: value }); setAuthMethod(null); return;
    }
    const digits = value.replace(/\D/g, '');
    if (digits.length < 8 || digits.length > 15) { setAuthError('Enter a phone number with 8–15 digits.'); return; }
    setAuthError(''); auth({ provider: 'phone', phone: value }); setAuthMethod(null);
  };

  const pages = {
    Onboarding: <OnboardingPage navigate={go} />,
    SignIn: <SignInPage navigate={go} />,
    Setup: <SetupPage navigate={go} goal={goal} setGoal={setGoal} plan={plan} setPlan={setPlan} protein={protein} setProtein={setProtein} />,
    Calibrate: <CalibratePage navigate={go} />,
    JoinCrew: <JoinCrewPage navigate={go} code={code} setCode={setCode} notify={notify} />,
    Main: <MainPage navigate={go} />,
    Camera: <CameraPage navigate={go} style={cameraStyle} setStyle={setCameraStyle} side={cameraSide} setSide={setCameraSide} timerOn={timerOn} setTimerOn={setTimerOn} notify={notify} />,
    RepVerify: <RepVerifyPage navigate={go} reps={reps} setReps={setReps} onComplete={completeCheckin} saving={checkinSaving} />,
    DayCard: <DayCardPage navigate={go} style={cardStyle} setStyle={setCardStyle} notify={notify} />,
    Posted: <PostedPage navigate={go} />,
    Notifications: <NotificationsPage navigate={go} notify={notify} />,
  };

  return <div className={styles.root}>
    {pages[screen] || <OnboardingPage navigate={go} />}
    {localNotice && <div role="status" aria-live="polite" className={styles.toast}>{localNotice}</div>}
    {authMethod && <div className={styles.modalBackdrop} onMouseDown={(event) => { if (event.target === event.currentTarget) setAuthMethod(null); }}>
      <section className={styles.authDialog} role="dialog" aria-modal="true" aria-labelledby="auth-title">
        <div className={styles.dialogTop}><div><span className={styles.eyebrow}>Your account</span><h2 id="auth-title">Continue with {authMethod}</h2></div><IconButton label="Close" onClick={() => setAuthMethod(null)}><X size={18} /></IconButton></div>
        <form onSubmit={submitAuth} noValidate>
          <label className={styles.fieldLabel} htmlFor="auth-value">{authMethod === 'email' ? 'Email address' : 'Phone number'}</label>
          <input id="auth-value" autoFocus type={authMethod === 'email' ? 'email' : 'tel'} inputMode={authMethod === 'email' ? 'email' : 'tel'} autoComplete={authMethod === 'email' ? 'email' : 'tel'} placeholder={authMethod === 'email' ? 'you@example.com' : '+1 555 000 0000'} value={authValue} onChange={(event) => { setAuthValue(event.target.value); setAuthError(''); }} aria-invalid={Boolean(authError)} aria-describedby={authError ? 'auth-error' : undefined} />
          {authError && <p id="auth-error" className={styles.fieldError} role="alert">{authError}</p>}
          <PrimaryButton type="submit">Continue securely</PrimaryButton>
        </form>
        <button type="button" className={styles.dialogSwitch} onClick={() => { setAuthMethod(authMethod === 'email' ? 'phone' : 'email'); setAuthValue(''); setAuthError(''); }}>{authMethod === 'email' ? 'Use phone instead' : 'Use email instead'}</button>
        <p className={styles.dialogFootnote}>Your sign-in details are sent only through the authentication handler connected by the app.</p>
      </section>
    </div>}
  </div>;
}

function OnboardingPage({ navigate }) {
  return <main className={[styles.page, styles.onboardingPage].join(' ')}>
    <div className={styles.onboardingInner}>
      <div className={styles.brandRow}><span className={styles.wordmark}>showup</span><button type="button" className={styles.skipButton} onClick={() => navigate('Main')}>Skip</button></div>
      <div className={styles.welcomeArt}><div className={styles.welcomeImage}><img src={asset('hero.jpg')} alt="Runner moving through a training session" /></div><img className={styles.welcomeFlame} src={asset('icon_flame.png')} alt="" /></div>
      <Heading title={<>Show up.<br />Every day.</>} detail="Snap a check-in, log meals from a photo, and keep your crew honest. Your buddy handles the rest." />
      <div className={styles.onboardingDots} aria-label="Welcome, screen 1 of 3"><i className={styles.dotActive} /><i /><i /></div>
      <div className={styles.bottomActions}><PrimaryButton light onClick={() => navigate('SignIn')}>Get started</PrimaryButton><button type="button" className={styles.darkTextButton} onClick={() => navigate('SignIn')}>I have an account</button></div>
    </div>
  </main>;
}

function SignInPage({ navigate }) {
  const [mode, setMode] = useState('signIn');
  const [displayName, setDisplayName] = useState('');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [notice, setNotice] = useState('');

  const signIn = async (credentials) => {
    const supabase = createSupabaseBrowserClient();
    if (!supabase) throw new Error('Sign-in is unavailable until Showup is connected to Supabase.');
    const { data, error: signInError } = await supabase.auth.signInWithPassword(credentials);
    if (signInError) throw signInError;
    return data.user;
  };

  const submit = async (event) => {
    event.preventDefault(); setBusy(true); setError(''); setNotice('');
    try {
      const supabase = createSupabaseBrowserClient();
      if (!supabase) throw new Error('Sign-in is unavailable until Showup is connected to Supabase.');
      if (mode === 'signUp') {
        const { data, error: signUpError } = await supabase.auth.signUp({
          email: email.trim().toLowerCase(),
          password,
          options: { data: displayName.trim() ? { display_name: displayName.trim().slice(0, 80) } : {} },
        });
        if (signUpError) throw signUpError;
        if (!data.session || !data.user) {
          setNotice('Check your email to confirm your account. Then sign in here to set your plan.');
          return;
        }
        navigate('Setup');
        return;
      }

      const user = await signIn({ email: email.trim().toLowerCase(), password });
      const { data: profile, error: profileError } = await supabase.from('profiles').select('onboarded_at').eq('id', user.id).maybeSingle();
      if (profileError) throw profileError;
      navigate(profile?.onboarded_at ? 'Main' : 'Setup');
    } catch (cause) {
      setError(cause?.message || 'Could not sign in. Check your details and try again.');
    } finally { setBusy(false); }
  };

  const tryDemo = async () => {
    setBusy(true); setError(''); setNotice('');
    try {
      await signIn({ email: 'demo@showup.fit', password: 'ShowupDemo2026' });
      navigate('Main');
    } catch (cause) {
      setError(cause?.message || 'The demo account could not be opened. Try again in a moment.');
    } finally { setBusy(false); }
  };

  return <main className={[styles.page, styles.darkPage].join(' ')}>
    <div className={styles.narrowPage}>
      <div className={styles.brandHeader}><BackButton to="Onboarding" navigate={navigate} dark /><span className={styles.wordmark}>showup</span><span className={styles.headerSpacer} /></div>
      <div className={styles.signInArt}><img src={asset('crew.jpg')} alt="Friends cheering each other on" /></div>
      <Heading title={mode === 'signUp' ? <>Start showing<br />up.</> : <>Your crew is<br />waiting.</>} detail={mode === 'signUp' ? 'Create an account, set a plan that fits your week, then log your first check-in.' : 'Sign in to save your streak, Day Cards, meal logs and crew progress.'} />
      <div className={styles.emailAuth}>
        {mode === 'signUp' && <label className={styles.emailField}>Name<input autoComplete="name" value={displayName} onChange={(event) => setDisplayName(event.target.value)} placeholder="Your name" maxLength={80} /></label>}
        <form onSubmit={submit}>
          <label className={styles.emailField}>Email<input type="email" autoComplete="email" value={email} onChange={(event) => setEmail(event.target.value)} placeholder="you@example.com" required /></label>
          <label className={styles.emailField}>Password<input type="password" autoComplete={mode === 'signIn' ? 'current-password' : 'new-password'} value={password} onChange={(event) => setPassword(event.target.value)} placeholder={mode === 'signIn' ? 'Your password' : 'At least 8 characters'} minLength={mode === 'signUp' ? 8 : 1} required /></label>
          {error && <p className={styles.emailMessageError} role="alert">{error}</p>}
          {notice && <p className={styles.emailMessage} role="status">{notice}</p>}
          <PrimaryButton type="submit" light disabled={busy}>{busy ? 'Connecting…' : mode === 'signUp' ? 'Create account' : 'Sign in with email'}</PrimaryButton>
        </form>
        <button type="button" className={styles.demoButton} onClick={tryDemo} disabled={busy}><span><strong>Try the demo</strong><small>Open a ready-made Showup account</small></span><ArrowRight size={18} /></button>
        <button type="button" className={styles.emailSwitch} onClick={() => { setMode(mode === 'signIn' ? 'signUp' : 'signIn'); setError(''); setNotice(''); }}>{mode === 'signIn' ? 'New to Showup? Create an account' : 'Already have an account? Sign in'}</button>
        <p className={styles.terms}>By continuing you agree to the Terms and Privacy Policy.</p>
      </div>
    </div>
  </main>;
}

function SetupPage({ navigate, goal, setGoal, plan, setPlan, protein, setProtein }) {
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState('');
  const goals = ['Cut', 'Build', 'Stay consistent', 'Fight fit'];
  const cycleDay = (index) => setPlan((current) => current.map((activity, i) => i === index ? activityCycle[(activityCycle.indexOf(activity) + 1) % activityCycle.length] : activity));
  const savePlan = async () => {
    if (saving) return;
    setSaving(true); setError('');
    try {
      await saveOnboardingProfile({ goal, plan, proteinTarget: protein });
      navigate('Camera');
    } catch (cause) {
      setError(cause?.message || 'Your plan could not be saved. Please try again.');
    } finally { setSaving(false); }
  };
  const trainingDays = plan.filter((activity) => activity !== 'Rest').length;
  return <main className={[styles.page, styles.lightPage].join(' ')}>
    <div className={styles.narrowPage}>
      <div className={styles.stepHeader}><BackButton to="SignIn" navigate={navigate} /><Progress step={2} /><span className={styles.stepCount}>2/4</span></div>
      <Heading title="Set up your week" detail="Choose a plan you can keep. Save it to your profile, then take your first check-in." />
      <section className={styles.formSection} aria-labelledby="goal-heading"><h2 className={styles.sectionLabel} id="goal-heading">Goal</h2><div className={styles.goalOptions}>{goals.map((item) => <button key={item} type="button" onClick={() => setGoal(item)} aria-pressed={goal === item} className={[styles.choiceChip, goal === item ? styles.choiceSelected : ''].filter(Boolean).join(' ')}>{item}</button>)}</div></section>
      <section className={styles.formSection} aria-labelledby="split-heading"><div className={styles.sectionHeading}><h2 className={styles.sectionLabel} id="split-heading">Weekly split</h2><span>{trainingDays} training days · tap a day to change it</span></div><div className={styles.weekGrid}>{plan.map((activity, index) => <button key={days[index]} type="button" onClick={() => cycleDay(index)} aria-label={days[index] + ': ' + activity + '. Tap to change'} className={[styles.weekDay, activity === 'Rest' ? styles.restDay : ''].filter(Boolean).join(' ')}><span>{days[index]}</span><i style={{ backgroundColor: activityColors[activity] }} /><b>{activity}</b></button>)}</div></section>
      <section className={styles.proteinCard} aria-label="Daily protein target"><div><span>Daily protein target</span><strong>{protein} <small>g</small></strong></div><div className={styles.stepper}><IconButton label="Less protein" onClick={() => setProtein((value) => Math.max(60, value - 5))}><span aria-hidden="true">−</span></IconButton><IconButton label="More protein" dark onClick={() => setProtein((value) => Math.min(250, value + 5))}><Plus size={17} /></IconButton></div></section>
      {error && <p className={styles.setupError} role="alert">{error}</p>}
      <div className={styles.stickyAction}><PrimaryButton disabled={saving} onClick={savePlan}>{saving ? 'Saving plan…' : 'Save plan and check in'}</PrimaryButton></div>
    </div>
  </main>;
}

function CalibratePage({ navigate }) {
  const checks = [['Full body in frame', 'Done', true], ['Good light', 'Done', true], ['Phone at hip height', 'Checking…', false]];
  return <main className={[styles.page, styles.lightPage].join(' ')}><div className={styles.narrowPage}>
    <div className={styles.stepHeader}><BackButton to="Setup" navigate={navigate} /><Progress step={3} /><span className={styles.stepCount}>3/4</span></div>
    <Heading title="Find your frame" detail="Prop your phone up and step back until your whole body shows." />
    <div className={styles.calibratePreview}><img src={asset('athlete_cutout.png')} alt="Example full-body pose in the camera frame" /><PoseFigure className={styles.poseFigure} /><span className={styles.trackingBadge}><i />17 joints tracked</span></div>
    <div className={styles.checkList} aria-label="Camera setup checks">{checks.map(([label, state, done]) => <div className={styles.checkRow} key={label}><span>{label}</span><b className={done ? '' : styles.checking}>{state}</b></div>)}</div>
    <p className={styles.privacyNote}><LockKeyhole size={16} strokeWidth={1.8} aria-hidden="true" />Reps are counted on your phone. Video never leaves it.</p>
    <div className={styles.stickyAction}><PrimaryButton onClick={() => navigate('JoinCrew')}>Looks good</PrimaryButton></div>
  </div></main>;
}

function PoseFigure({ className = '' }) {
  return <svg className={className} viewBox="0 0 350 452" aria-hidden="true"><g fill="none" stroke="currentColor" strokeWidth="3.5" strokeLinecap="round"><path d="M85 55 25 120 95 120 175 105 255 120 325 120 265 55M175 105v195m-50 0h100m-100 0-3 130m103-130-3 130M95 120l30 180m130-180-30 180" opacity=".88" /></g><g fill="#5B3BFF" stroke="#fff" strokeWidth="2.5"><circle cx="175" cy="62" r="7"/><circle cx="85" cy="55" r="6"/><circle cx="25" cy="120" r="6"/><circle cx="95" cy="120" r="6"/><circle cx="255" cy="120" r="6"/><circle cx="325" cy="120" r="6"/><circle cx="265" cy="55" r="6"/><circle cx="175" cy="105" r="6"/><circle cx="125" cy="300" r="6"/><circle cx="225" cy="300" r="6"/><circle cx="122" cy="430" r="6"/><circle cx="222" cy="430" r="6"/></g></svg>;
}

function JoinCrewPage({ navigate, code, setCode, notify }) {
  const members = [['R', '#fff', '#0a0a0a'], ['A', '#5b3bff', '#fff'], ['N', '#2a2a2a', '#fff'], ['K', '#2a2a2a', '#fff']];
  const shareInvite = async () => {
    const text = 'Join Gym Bros on Showup. Invite code: ' + code;
    try { if (navigator.share) await navigator.share({ title: 'Join Gym Bros', text }); else if (navigator.clipboard) { await navigator.clipboard.writeText(text); notify('Invite copied to your clipboard.'); } else notify('Invite code: ' + code); } catch { /* Share sheet dismissed. */ }
  };
  return <main className={[styles.page, styles.lightPage].join(' ')}><div className={styles.narrowPage}>
    <div className={styles.stepHeader}><BackButton to="Calibrate" navigate={navigate} /><Progress step={4} /><span className={styles.stepCount}>4/4</span></div>
    <Heading title="Join your crew" detail="Streaks are easier when someone's watching. Join with a code from a friend." />
    <div className={styles.fieldGroup}><label className={styles.sectionLabel} htmlFor="invite-code">Invite code</label><div className={styles.codeField}><input id="invite-code" value={code} onChange={(event) => setCode(event.target.value.toUpperCase().replace(/[^A-Z0-9-]/g, '').slice(0, 16))} autoCapitalize="characters" autoComplete="off" aria-label="Invite code" /><IconButton label="Scan QR code" onClick={() => notify('QR scanning is ready to connect to the camera flow.')}><ScanLine size={18} /></IconButton></div></div>
    <section className={styles.crewInvite} aria-label="Gym Bros invitation"><div className={styles.inviteTop}><div><span>Rahul invited you to</span><h2>Gym Bros</h2></div><span className={styles.battleBadge}><i />Battle tonight</span></div><div className={styles.memberLine}><div className={styles.avatarStack}>{members.map(([initial, bg, color]) => <span key={initial} style={{ backgroundColor: bg, color }}>{initial}</span>)}</div><span>4 members · 41-day best streak</span></div><div className={styles.crewStats}>{[['5×', 'a week'], ['6:30', 'usual time'], ['12', 'battles won']].map(([value, label]) => <div key={label}><b>{value}</b><span>{label}</span></div>)}</div></section>
    <div className={styles.secondaryActions}><button type="button" className={styles.secondaryButton} onClick={() => navigate('Crew')}><Plus size={16} />Create a crew</button><button type="button" className={styles.secondaryButton} onClick={shareInvite}><Share2 size={16} />Share invite link</button></div>
    <div className={styles.stickyAction}><PrimaryButton onClick={() => { if (code.trim().length < 4) { notify('Enter a valid invite code to continue.'); return; } navigate('Main'); }}>Join Gym Bros and finish</PrimaryButton></div>
  </div></main>;
}

function MainPage({ navigate }) {
  const [quote, setQuote] = useState(null);
  const [quoteState, setQuoteState] = useState('loading');
  useEffect(() => {
    let mounted = true;
    getDailyQuote().then((value) => { if (mounted) { setQuote(value); setQuoteState(value ? 'ready' : 'empty'); } })
      .catch(() => { if (mounted) setQuoteState('error'); });
    return () => { mounted = false; };
  }, []);
  const week = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
  const t = useTodayData();
  const live = t?.signedIn && !t.error;
  const weekState = (index) => { if (!live) return index < 3 ? styles.weekComplete : index === 3 ? styles.weekToday : ''; const d = t.week[index]; return d.done ? styles.weekComplete : d.today ? styles.weekToday : ''; };
  const streak = live ? t.streak : 23;
  const sessionGoal = live ? t.sessionGoal : 6;
  const sessions = live ? t.sessions : 4;
  return <main className={[styles.page, styles.lightPage, styles.dashboardPage].join(' ')}><div className={styles.dashboard}>
    <header className={styles.todayHeader}><div className={styles.profileHello}><span className={styles.profileAvatar} style={live && t.avatar ? { backgroundImage: `url(${t.avatar})`, backgroundSize: 'cover', color: 'transparent' } : undefined}>{live ? t.initial : 'S'}</span><div><span>{live ? t.dateLabel : new Date().toLocaleDateString([], { weekday: 'long', day: 'numeric', month: 'short' })}</span><h1>{live ? `${t.greeting}, ${t.name}` : 'Welcome to Showup'}</h1></div></div><IconButton label="Notifications" onClick={() => navigate('Notifications')}><Bell size={19} strokeWidth={1.8} /></IconButton></header>
    <section className={styles.streakCard} aria-label={`Current streak: ${streak} days`}><img src={asset('icon_flame.png')} alt="" /><span className={styles.cardEyebrow}>Current streak</span><strong>{streak}<small> {streak === 1 ? 'day' : 'days'}</small></strong><div className={styles.weekDots}>{week.map((day, index) => <span key={index}><i>{day}</i><b className={weekState(index)} /></span>)}</div><button type="button" className={styles.checkinSlider} onClick={() => navigate('Camera')}><span><ScanLine size={19} /></span><b>{live && t.checkedInToday ? `Checked in · day ${streak} · make a Day Card` : `Slide to check in · ${live ? t.todaySplit : 'Push'}${live && /day$/i.test(t.todaySplit) ? '' : ' day'}`}</b><span aria-hidden="true">›››</span></button></section>
    <section className={styles.quoteCard} aria-label="Daily quote"><span className={styles.quoteGlyph}>“</span><div className={styles.quoteCopy}><p>{quote?.quote || (quoteState === 'loading' ? 'Loading today’s reminder…' : 'Today’s quote is unavailable right now.')}</p><span>{quote ? `— ${quote.author}` : 'DAILY QUOTE'}</span></div><nav aria-label="Progress links"><a href="/journey">Journey <ArrowRight size={14} /></a><a href="/meals">Meals <ArrowRight size={14} /></a></nav></section>
    <div className={styles.todayHeading}><h2>Today</h2><button type="button" onClick={() => window.location.assign('/journey')}>See journey</button></div>
    <div className={styles.todayMetrics}><button type="button" className={styles.metricCard} onClick={() => navigate('Nutrition')}><span>Protein <small>{live ? (t.proteinLeft ? `${t.proteinLeft} g left` : 'target hit') : '46 g left'}</small></span><strong>{live ? t.protein : 84} <small>/ {live ? t.proteinTarget : 130} g</small></strong><i className={styles.metricProgress}><b style={{ width: `${live ? Math.min(100, Math.round((t.protein / t.proteinTarget) * 100)) : 65}%` }} /></i></button><button type="button" className={styles.metricCard} onClick={() => navigate('Progress')}><span>This week <small>Goal {sessionGoal}</small></span><strong>{sessions} <small>{sessions === 1 ? 'session' : 'sessions'}</small></strong><i className={styles.sessionProgress}>{Array.from({ length: sessionGoal }, (_, i) => i + 1).map((x) => <b key={x} className={x <= sessions ? styles.sessionDone : ''} />)}</i></button></div>
    <button type="button" className={styles.royaleBanner} onClick={() => navigate('Lobby')}><span className={styles.royaleIcon}><Zap size={20} /></span><span className={styles.royaleText}><small>Rep Royale · {live && t.challenge ? <>today <i />{t.challenge.hoursLeft}h left</> : 'live crew battles'}</small><b>{live && t.challenge ? `${t.challenge.title}${t.challenge.best != null ? ` · crew best ${t.challenge.best}` : ''}` : live ? 'Start a battle with your crew' : '60s squats · crew best 51'}</b></span><span className={styles.battleButton}>Battle</span></button>
    <button type="button" className={styles.crewBanner} onClick={() => navigate(live && t.crewName ? 'SessionPlan' : live ? 'Crew' : 'Buddy')}><img src={asset('crew.jpg')} alt="" /><span><b>{live ? (t.crewName ? `${t.crewName}${t.plan ? ` · ${t.plan.time}` : ''}` : 'Find your crew') : 'Gym Bros · 6:30 PM'}</b><small>{live ? (t.plan ? (t.plan.others.length ? `${t.plan.others.slice(0, 2).join(' and ')} ${t.plan.others.length === 1 ? 'is' : 'are'} in` : 'Be the first in') : t.crewName ? 'No session planned yet' : 'Start one or join with a code') : 'Rahul and Ameen are in'}</small></span><span className={styles.crewOnline}><i />{live ? (t.plan ? `${t.plan.going} in` : '') : '3 in'}</span></button>
    <nav className={styles.tabBar} aria-label="Main navigation"><button type="button" aria-current="page" aria-label="Today" className={styles.tabActive}><House size={21} /></button><button type="button" aria-label="Royale" onClick={() => navigate('RoyaleHub')}><Zap size={21} /></button><button type="button" aria-label="Check in" className={styles.tabCheckin} onClick={() => navigate('Camera')}><Plus size={24} /></button><button type="button" aria-label="Crew" onClick={() => navigate('Crew')}><Users size={21} /></button><button type="button" aria-label="Profile" onClick={() => navigate('Profile')}><span className={styles.profileGlyph}>{live ? t.initial : 'S'}</span></button></nav>
  </div></main>;
}

function CameraPage({ navigate, style, setStyle, side, setSide, timerOn, setTimerOn, notify }) {
  const photoInput = useRef(null);
  const stylesList = ['Poster', 'Sprint', 'Clean', 'Night'];
  const background = style === 'Poster' ? 'bg_pink.jpg' : style === 'Sprint' ? 'bg_violet.jpg' : style === 'Clean' ? null : 'flex.jpg';
  const capturePhoto = (file) => {
    if (!file) return;
    if (!file.type.startsWith('image/') || file.size > 12 * 1024 * 1024) {
      notify('Choose an image under 12 MB for your check-in.');
      return;
    }
    const reader = new FileReader();
    reader.onload = () => {
      try { window.localStorage.setItem('showupDayCardPhoto', String(reader.result || '')); } catch {
        try { window.sessionStorage.setItem('showupDayCardPhoto', String(reader.result || '')); } catch { notify('Add this photo again in the Day Card editor.'); }
      }
      navigate('RepVerify');
    };
    reader.onerror = () => notify('This photo could not be opened. Try another image.');
    reader.readAsDataURL(file);
  };
  return <main className={[styles.page, styles.cameraPage].join(' ')}><div className={styles.cameraScreen}>
    <Header back="Main" navigate={navigate} title="Day 24 check-in" detail="Push day · 6:42 PM" dark right={<IconButton dark label="Flip camera" onClick={() => setSide(side === '1×' ? '0.5×' : '1×')}><RotateCw size={18} /></IconButton>} />
    <div className={[styles.cameraPreview, !background ? styles.cameraClean : ''].filter(Boolean).join(' ')} style={background ? { backgroundImage: 'url("' + asset(background) + '")' } : undefined}>
      <img className={styles.cameraAthlete} src={asset('athlete_cutout.png')} alt="Example mirror check-in framing" />
      <div className={styles.frameGuide} aria-hidden="true" /><span className={styles.cameraPill}><i />Body in frame</span><span className={styles.zoomPill}>{side === '1×' ? '0.5×　1×' : '0.5×　1×'}</span>
      <p className={styles.privacyPill}><ShieldCheck size={16} />Your photo is never edited. Only the background behind you changes.</p>
    </div>
    <div className={styles.styleChoices} aria-label="Day Card background">{stylesList.map((item) => <button key={item} type="button" onClick={() => setStyle(item)} aria-pressed={style === item} className={style === item ? styles.styleSelected : ''}>{item}</button>)}</div>
    <div className={styles.cameraControls}><button type="button" aria-label="Last Day Card" className={styles.lastCardThumb} onClick={() => navigate('DayCard')}><img src={asset('flex.jpg')} alt="" /></button><input ref={photoInput} type="file" accept="image/*" capture="environment" aria-label="Take or choose your check-in photo" style={{ display: 'none' }} onChange={(event) => { capturePhoto(event.target.files?.[0]); event.target.value = ''; }} /><button type="button" aria-label="Take photo" className={styles.shutter} onClick={() => photoInput.current?.click()}><span /></button><IconButton dark label={timerOn ? 'Turn timer off' : 'Turn timer on'} onClick={() => setTimerOn(!timerOn)}><Timer size={19} /></IconButton></div>
    <p className={styles.cameraFootnote}>Mirror selfie or front camera · {timerOn ? '3 s timer' : 'timer off'}</p>
  </div></main>;
}

function RepVerifyPage({ navigate, reps, setReps, onComplete, saving }) {
  const [demo, setDemo] = useState(false);
  const done = reps >= 10;
  useEffect(() => {
    setDemo(new URLSearchParams(window.location.search).get('demo') === '1');
  }, []);
  const recordRep = () => setReps((value) => Math.min(10, value + 1));
  return <main className={[styles.page, styles.darkPage, styles.verifyPage].join(' ')}><div className={styles.verifyScreen}>
    <Header back="Camera" navigate={navigate} title="Earn your check-in" detail="10 squats to unlock Day 24" dark />
    <div className={styles.repCamera}><PoseCamera exercise="squat" reps={reps} target={10} demo={demo} onRep={recordRep} onDemoRep={recordRep} /></div>
    <div className={styles.repMetrics}><div><span>Depth</span><b>Knee angle under 100°</b></div><div><span>Rep pace</span><b>400 ms minimum</b></div></div>
    <p className={styles.repPrivacy}><ShieldCheck size={16} />Your crew only sees reps the camera counted. Half reps don't count.</p>
    <div className={styles.repBottom}>{done ? <PrimaryButton light disabled={saving} onClick={onComplete}>{saving ? 'Saving check-in…' : 'Make my Day Card'}</PrimaryButton> : <span>{10 - reps} more to unlock your Day Card</span>}</div>
  </div></main>;
}

function DayCardPage({ navigate, style, setStyle, notify }) {
  const background = style === 'poster' ? 'bg_pink.jpg' : style === 'sprint' ? 'bg_violet.jpg' : null;
  const saveCard = async () => {
    if (navigator.share) { try { await navigator.share({ title: 'My Showup Day Card', text: 'Day 23 · Push day, done' }); return; } catch { return; } }
    notify('Day Card is ready to save from your browser.');
  };
  return <main className={[styles.page, styles.dayCardPage].join(' ')}><div className={styles.dayCardScreen}>
    <Header back="Main" navigate={navigate} title="Day Card" dark right={<IconButton dark label="Share Day Card" onClick={saveCard}><Share2 size={18} /></IconButton>} />
    <article className={styles.dayCardArtwork} aria-label="Preview: Day 23, Push day done"><div className={styles.artPhoto} style={background ? { backgroundImage: 'url("' + asset(background) + '")' } : undefined}><img src={asset('athlete_cutout.png')} alt="Your check-in photo, cut out" /><span className={styles.artDay}>Day 23</span><span className={styles.artDate}>Thu, 10 Dec</span></div><div className={styles.artTitle}><strong>Push day, done</strong><span>Gym Bros</span></div><div className={styles.ticketPerforation} aria-hidden="true" /><div className={styles.artMetrics}><div><span>Time</span><b>6:42 PM</b></div><div><span>Duration</span><b>58 min</b></div><div><span>New best</span><b>Bench 62.5 kg</b></div><div><span>Crew</span><b>3 showed up</b></div></div><div className={styles.barcode}><span>{Array.from({ length: 34 }, (_, index) => <i key={index} style={{ width: [1, 2, 3][index % 3] }} />)}</span><small>#0023</small></div></article>
    <div className={styles.cardStyleSwitch} role="group" aria-label="Day Card style">{[['poster', 'Poster'], ['sprint', 'Sprint'], ['clean', 'Clean']].map(([id, label]) => <button key={id} type="button" aria-pressed={style === id} className={style === id ? styles.selected : ''} onClick={() => setStyle(id)}>{label}</button>)}</div>
    <div className={styles.dayCardActions}><IconButton dark label="Save to photos" onClick={() => notify('Day Card is ready to save from your browser.')}><ImageDown size={19} /></IconButton><PrimaryButton onClick={() => navigate('Posted')}><span className={styles.sendBubble}><Share2 size={17} /></span>Slide to post to crew <span className={styles.slideArrows}>›››</span></PrimaryButton></div>
  </div></main>;
}

function PostedPage({ navigate }) {
  const reactions = [['R', 'Rahul', 'beat my 41 then talk', 'now', '#0a0a0a'], ['A', 'Ameen', 'ok ok, coming tomorrow', '1m', '#5b3bff']];
  return <main className={[styles.page, styles.lightPage, styles.postedPage].join(' ')}><div className={styles.narrowPage}>
    <div className={styles.closeHeader}><span /><IconButton label="Close" onClick={() => navigate('Main')}><X size={18} /></IconButton></div>
    <div className={styles.postedArtwork}><img src={asset('bg_violet.jpg')} alt="" /><img className={styles.postedAthlete} src={asset('athlete_cutout.png')} alt="Your Day 24 check-in card" /><span>Day 24</span><b>10 reps verified</b></div>
    <Heading centered title="Posted to Gym Bros" detail="Rahul and Ameen will see it on their Today screen." />
    <div className={styles.streakSummary}><img src={asset('icon_flame.png')} alt="" /><div><strong>Day 24 streak</strong><span>+1 today · best is 41</span></div><b>+1</b></div>
    <section className={styles.reactions} aria-labelledby="reaction-heading"><h2 id="reaction-heading">Crew reactions</h2>{reactions.map(([initial, name, text, time, background]) => <div key={initial} className={styles.reactionRow}><span style={{ backgroundColor: background }}>{initial}</span><p><b>{name}</b> {text}</p><small>{time}</small></div>)}</section>
    <div className={styles.postedActions}><Link href="/daycard" style={{ minHeight: 48, border: '1px solid #e8e8e6', borderRadius: 24, background: '#fff', color: '#0a0a0a', display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 8, fontSize: 14, fontWeight: 600, textDecoration: 'none' }}><ImageDown size={17} />Edit and share your Day Card</Link><PrimaryButton onClick={() => navigate('Lobby')}><Zap size={18} />Challenge Rahul to a battle</PrimaryButton><button type="button" onClick={() => navigate('Main')}>Back to Today</button></div>
  </div></main>;
}

function NotificationsPage({ navigate, notify }) {
  const today = [
    { icon: <Zap size={18} />, title: 'Rahul challenged you', detail: 'Squats · 60 seconds · now', time: 'Accept', action: () => navigate('Lobby'), unread: true },
    { icon: <ScanLine size={18} />, title: 'Ameen checked in', detail: 'Pull day · Day 41', time: '6:12 PM', unread: true },
    { icon: <Trophy size={18} />, title: '100 push-ups this week', detail: 'Crew at 64 / 100 · you did 18', time: '5:30 PM', unread: true },
    { icon: <Sparkles size={18} />, title: 'Buddy', detail: '14 g protein left. Paneer roll after push?', time: '4:00 PM', unread: true },
  ];
  const earlier = [
    { icon: <Heart size={18} />, title: 'Nikhil and 5 others reacted', detail: 'Your Day 22 card', time: 'Yesterday' },
    { icon: <Zap size={18} />, title: 'You won vs Rahul', detail: '51 to 46 squats · form 94%', time: 'Tue' },
    { icon: <Trophy size={18} />, title: 'New challenge from Gym Bros', detail: '7-day plank streak starts Monday', time: 'Mon' },
  ];
  const row = (item) => <div className={styles.notificationRow} key={item.title}><span className={styles.notificationIcon}>{item.icon}{item.unread && <i />}</span><div className={styles.notificationCopy}><b>{item.title}</b><span>{item.detail}</span></div>{item.action ? <button type="button" className={styles.acceptButton} onClick={item.action}>{item.time}</button> : <span className={styles.notificationTime}>{item.time}</span>}</div>;
  return <main className={[styles.page, styles.lightPage, styles.notificationsPage].join(' ')}><div className={styles.narrowPage}>
    <Header back="Main" navigate={navigate} title="Notifications" detail="4 new" right={<IconButton label="Notification settings" onClick={() => navigate('Settings')}><Settings2 size={19} /></IconButton>} />
    <h2 className={styles.notificationSection}>Today</h2><div>{today.map(row)}</div><h2 className={styles.notificationSection}>Earlier</h2><div>{earlier.map(row)}</div>
  </div></main>;
}
