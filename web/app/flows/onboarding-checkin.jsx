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
import { dicebear } from '../../lib/avatar';
import PoseCamera from '../../components/PoseCamera';

const asset = (name) => '/assets/' + name;
const plural = (n, one, many = one + 's') => `${n} ${n === 1 ? one : many}`;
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
  const [goal, setGoal] = useState('Lose fat');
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
  const [verified, setVerified] = useState(true);
  const today = useTodayData();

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
  const [justPhoto, setJustPhoto] = useState('');
  const completeCheckin = async (skipped = false) => {
    if (checkinSaving) return;
    setCheckinSaving(true);
    if (skipped) setVerified(false);
    try {
      let photoDataUrl = '';
      try { photoDataUrl = window.localStorage.getItem('showupDayCardPhoto') || window.sessionStorage.getItem('showupDayCardPhoto') || ''; } catch { /* Photo can be added again later. */ }
      setJustPhoto(photoDataUrl);
      try { window.sessionStorage.setItem('showup:lastReps', String(skipped ? 0 : reps)); } catch { /* optional */ }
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
    Camera: <CameraPage navigate={go} style={cameraStyle} setStyle={setCameraStyle} side={cameraSide} setSide={setCameraSide} timerOn={timerOn} setTimerOn={setTimerOn} notify={notify} today={today} />,
    RepVerify: <RepVerifyPage navigate={go} reps={reps} setReps={setReps} onComplete={() => completeCheckin(false)} onSkip={() => completeCheckin(true)} saving={checkinSaving} today={today} />,
    DayCard: <DayCardPage navigate={go} style={cardStyle} setStyle={setCardStyle} notify={notify} today={today} reps={verified ? reps : 0} photo={justPhoto} />,
    Posted: <PostedPage navigate={go} today={today} reps={verified ? reps : 0} photo={justPhoto} />,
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
  const start = (mode) => { try { sessionStorage.setItem('showup:authMode', mode); } catch { /* storage off */ } navigate('SignIn'); };
  const points = [['Check in daily', 'One photo a day keeps your streak alive.'], ['Count reps with your camera', 'Squats, push-ups and jumping jacks, counted for you.'], ['Train with friends', 'Join a crew, plan sessions and race each other live.']];
  return <main className={[styles.page, styles.onboardingPage].join(' ')}>
    <div className={styles.onboardingInner}>
      <div className={styles.brandRow}><span className={styles.wordmark}><img src="/brand/showup-mark.png" alt="" width="26" height="26" style={{ borderRadius: 8, verticalAlign: "-6px", marginRight: 8 }} />showup</span></div>
      <div className={styles.welcomeArt}><div className={styles.welcomeImage}><img src={asset('hero.jpg')} alt="Runner moving through a training session" /></div><img className={styles.welcomeFlame} src={asset('icon_flame.png')} alt="" /></div>
      <Heading title={<>Show up.<br />Every day.</>} detail="A simple way to stay consistent with your workouts." />
      <ul className={styles.welcomePoints}>{points.map(([title, detail]) => <li key={title}><Check size={16} strokeWidth={2.4} /><span><b>{title}</b><small>{detail}</small></span></li>)}</ul>
      <div className={styles.bottomActions}>
        <PrimaryButton light onClick={() => start('signUp')}>Create an account</PrimaryButton>
        <button type="button" className={styles.darkTextButton} onClick={() => start('demo')}>Look around with a demo account</button>
        <button type="button" className={styles.darkTextButton} onClick={() => start('signIn')}>I already have an account</button>
      </div>
    </div>
  </main>;
}

function SignInPage({ navigate }) {
  const [mode, setMode] = useState(() => { try { const m = sessionStorage.getItem('showup:authMode'); return m === 'signUp' ? 'signUp' : 'signIn'; } catch { return 'signIn'; } });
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
      const msg = cause?.message || '';
      setError(/invalid login credentials/i.test(msg) ? 'Email or password is wrong. Try again or reset your password.'
        : /already registered|already exists/i.test(msg) ? 'An account with this email already exists. Sign in instead.'
        : msg || 'Could not sign in. Check your details and try again.');
    } finally { setBusy(false); }
  };

  const forgotPassword = async () => {
    const value = email.trim().toLowerCase();
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value)) { setError('Enter your email above, then tap Forgot password.'); return; }
    setBusy(true); setError(''); setNotice('');
    try {
      const supabase = createSupabaseBrowserClient();
      const { error: resetError } = await supabase.auth.resetPasswordForEmail(value, { redirectTo: 'https://showup.zevora.io' });
      if (resetError) throw resetError;
      setNotice('Check your email for a link to reset your password.');
    } catch (cause) {
      setError(cause?.message || 'Could not send the reset email. Try again in a minute.');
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

  useEffect(() => {
    let wantsDemo = false;
    try { wantsDemo = sessionStorage.getItem('showup:authMode') === 'demo'; sessionStorage.removeItem('showup:authMode'); } catch { /* storage off */ }
    if (wantsDemo) tryDemo();
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  return <main className={[styles.page, styles.darkPage].join(' ')}>
    <div className={styles.narrowPage}>
      <div className={styles.brandHeader}><BackButton to="Onboarding" navigate={navigate} dark /><span className={styles.wordmark}><img src="/brand/showup-mark.png" alt="" width="26" height="26" style={{ borderRadius: 8, verticalAlign: "-6px", marginRight: 8 }} />showup</span><span className={styles.headerSpacer} /></div>
      <div className={styles.signInArt}><img src={asset('crew.jpg')} alt="Friends cheering each other on" /></div>
      <Heading title={mode === 'signUp' ? <>Start showing<br />up.</> : <>Your crew is<br />waiting.</>} detail={mode === 'signUp' ? 'It takes a minute. Then pick how often you want to train.' : 'Sign in to pick up where you left off.'} />
      <div className={styles.emailAuth}>
        {mode === 'signUp' && <label className={styles.emailField}>Name<input autoComplete="name" value={displayName} onChange={(event) => setDisplayName(event.target.value)} placeholder="Your name" maxLength={80} /></label>}
        <form onSubmit={submit}>
          <label className={styles.emailField}>Email<input type="email" autoComplete="email" value={email} onChange={(event) => setEmail(event.target.value)} placeholder="you@example.com" required /></label>
          <label className={styles.emailField}>Password<input type="password" autoComplete={mode === 'signIn' ? 'current-password' : 'new-password'} value={password} onChange={(event) => setPassword(event.target.value)} placeholder={mode === 'signIn' ? 'Your password' : 'At least 8 characters'} minLength={mode === 'signUp' ? 8 : 1} required /></label>
          {error && <p className={styles.emailMessageError} role="alert">{error}</p>}
          {notice && <p className={styles.emailMessage} role="status">{notice}</p>}
          <PrimaryButton type="submit" light disabled={busy}>{busy ? 'Connecting…' : mode === 'signUp' ? 'Create account' : 'Sign in with email'}</PrimaryButton>
        </form>
        {mode === 'signIn' && <button type="button" className={styles.emailSwitch} onClick={forgotPassword} disabled={busy}>Forgot password?</button>}
        <button type="button" className={styles.demoButton} onClick={tryDemo} disabled={busy}><span><strong>Try the demo</strong><small>See the app with a month of example data</small></span><ArrowRight size={18} /></button>
        <button type="button" className={styles.emailSwitch} onClick={() => { setMode(mode === 'signIn' ? 'signUp' : 'signIn'); setError(''); setNotice(''); }}>{mode === 'signIn' ? 'New to Showup? Create an account' : 'Already have an account? Sign in'}</button>
        <p className={styles.terms}>By continuing you agree to the Terms and Privacy Policy.</p>
      </div>
    </div>
  </main>;
}

function SetupPage({ navigate, goal, setGoal, protein, setProtein }) {
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState('');
  const [daysPerWeek, setDaysPerWeek] = useState(4);
  const [touchedProtein, setTouchedProtein] = useState(false);
  const [editing, setEditing] = useState(false);
  // Opened from Settings: start from the saved plan and go back there after saving.
  useEffect(() => {
    let edit = false;
    try { edit = sessionStorage.getItem('showup:editPlan') === '1'; sessionStorage.removeItem('showup:editPlan'); } catch { /* storage off */ }
    if (!edit) return;
    setEditing(true);
    const supabase = createSupabaseBrowserClient();
    supabase?.auth.getUser().then(async ({ data }) => {
      if (!data?.user) return;
      const { data: profile } = await supabase.from('profiles').select('goal,days_per_week,protein_target_g').eq('id', data.user.id).maybeSingle();
      if (!profile) return;
      const label = { lose_fat: 'Lose fat', build_muscle: 'Build muscle', get_fit: 'Get fitter', stay_consistent: 'Stay consistent' }[profile.goal];
      if (label) setGoal(label);
      if (profile.days_per_week) setDaysPerWeek(profile.days_per_week);
      if (profile.protein_target_g) { setProtein(profile.protein_target_g); setTouchedProtein(true); }
    });
  }, []); // eslint-disable-line react-hooks/exhaustive-deps
  const goals = [['Lose fat', 'Get leaner, keep strength'], ['Build muscle', 'Get bigger and stronger'], ['Get fitter', 'More energy and stamina'], ['Stay consistent', 'Just keep showing up']];
  const suggested = { 'Lose fat': 130, 'Build muscle': 150, 'Get fitter': 110, 'Stay consistent': 100 };
  const chooseGoal = (item) => { setGoal(item); if (!touchedProtein) setProtein(suggested[item] || 120); };
  const savePlan = async () => {
    if (saving) return;
    setSaving(true); setError('');
    try {
      await saveOnboardingProfile({ goal, daysPerWeek, proteinTarget: protein });
      navigate(editing ? 'Settings' : 'JoinCrew');
    } catch (cause) {
      setError(cause?.message || 'Your plan could not be saved. Please try again.');
    } finally { setSaving(false); }
  };
  const planName = daysPerWeek <= 3 ? 'full-body workouts' : daysPerWeek === 4 ? 'upper body / lower body days' : 'push, pull and leg days';
  return <main className={[styles.page, styles.lightPage].join(' ')}>
    <div className={styles.narrowPage}>
      <div className={styles.stepHeader}><BackButton to={editing ? 'Settings' : 'SignIn'} navigate={navigate} />{editing ? <span className={styles.stepCount}>Your plan</span> : <><Progress step={1} /><span className={styles.stepCount}>Step 1 of 2</span></>}</div>
      <Heading title={editing ? 'Edit your plan' : 'What are you training for?'} detail={editing ? 'Changes apply from today.' : 'You can change all of this later in Settings.'} />
      <section className={styles.formSection} aria-labelledby="goal-heading"><h2 className={styles.sectionLabel} id="goal-heading">Your goal</h2>
        <div className={styles.goalList}>{goals.map(([item, hint]) => <button key={item} type="button" aria-label={`${item}: ${hint}`} onClick={() => chooseGoal(item)} aria-pressed={goal === item} className={[styles.goalCard, goal === item ? styles.goalCardOn : ''].filter(Boolean).join(' ')}><b>{item}</b><small>{hint}</small></button>)}</div></section>
      <section className={styles.formSection} aria-labelledby="days-heading"><h2 className={styles.sectionLabel} id="days-heading">Workouts per week</h2>
        <div className={styles.goalOptions}>{[2, 3, 4, 5, 6].map((n) => <button key={n} type="button" onClick={() => setDaysPerWeek(n)} aria-pressed={daysPerWeek === n} className={[styles.choiceChip, daysPerWeek === n ? styles.choiceSelected : ''].filter(Boolean).join(' ')}>{n} days</button>)}</div>
        <p className={styles.setupHint}>We'll plan {planName} for you.</p></section>
      <section className={styles.proteinCard} aria-label="Daily protein goal"><div><span>Daily protein goal</span><strong>{protein} <small>grams</small></strong><small className={styles.setupHint}>Protein helps your muscles recover. We suggested this from your goal.</small></div><div className={styles.stepper}><IconButton label="Less protein" onClick={() => { setTouchedProtein(true); setProtein((value) => Math.max(60, value - 10)); }}><span aria-hidden="true">−</span></IconButton><IconButton label="More protein" dark onClick={() => { setTouchedProtein(true); setProtein((value) => Math.min(250, value + 10)); }}><Plus size={17} /></IconButton></div></section>
      {error && <p className={styles.setupError} role="alert">{error}</p>}
      <div className={styles.stickyAction}><PrimaryButton disabled={saving || !goal} onClick={savePlan}>{saving ? 'Saving…' : editing ? 'Save plan' : 'Continue'}</PrimaryButton></div>
    </div>
  </main>;
}

function CalibratePage({ navigate }) {
  useEffect(() => { navigate('JoinCrew'); }, [navigate]);
  return null;
}

function PoseFigure({ className = '' }) {
  return <svg className={className} viewBox="0 0 350 452" aria-hidden="true"><g fill="none" stroke="currentColor" strokeWidth="3.5" strokeLinecap="round"><path d="M85 55 25 120 95 120 175 105 255 120 325 120 265 55M175 105v195m-50 0h100m-100 0-3 130m103-130-3 130M95 120l30 180m130-180-30 180" opacity=".88" /></g><g fill="#5B3BFF" stroke="#fff" strokeWidth="2.5"><circle cx="175" cy="62" r="7"/><circle cx="85" cy="55" r="6"/><circle cx="25" cy="120" r="6"/><circle cx="95" cy="120" r="6"/><circle cx="255" cy="120" r="6"/><circle cx="325" cy="120" r="6"/><circle cx="265" cy="55" r="6"/><circle cx="175" cy="105" r="6"/><circle cx="125" cy="300" r="6"/><circle cx="225" cy="300" r="6"/><circle cx="122" cy="430" r="6"/><circle cx="222" cy="430" r="6"/></g></svg>;
}

function JoinCrewPage({ navigate, code, setCode, notify }) {
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const join = async (event) => {
    event?.preventDefault();
    const clean = code.trim().toUpperCase();
    if (clean.length < 4) { setError('Enter the code your friend sent you.'); return; }
    setBusy(true); setError('');
    try {
      const supabase = createSupabaseBrowserClient();
      const { error: joinError } = await supabase.rpc('join_crew', { p_invite_code: clean });
      if (joinError) throw joinError;
      notify('You joined the crew.');
      navigate('Main');
    } catch (cause) {
      setError(/invalid|expired|not found/i.test(cause?.message || '') ? 'That code didn’t work. Check it with your friend.' : (cause?.message || 'Could not join that crew.'));
    } finally { setBusy(false); }
  };
  return <main className={[styles.page, styles.lightPage].join(' ')}><div className={styles.narrowPage}>
    <div className={styles.stepHeader}><BackButton to="Setup" navigate={navigate} /><Progress step={2} /><span className={styles.stepCount}>Step 2 of 2</span></div>
    <Heading title="Train with friends?" detail="A crew sees each other's check-ins and can race each other live. You can do this later too." />
    <form className={styles.fieldGroup} onSubmit={join}><label className={styles.sectionLabel} htmlFor="invite-code">Have a crew code from a friend?</label>
      <div className={styles.codeField}><input id="invite-code" value={code} placeholder="e.g. 7K2PQ9AB" onChange={(event) => setCode(event.target.value.toUpperCase().replace(/[^A-Z0-9-]/g, '').slice(0, 16))} autoCapitalize="characters" autoComplete="off" aria-label="Crew code" /></div>
      {error && <p className={styles.setupError} role="alert">{error}</p>}
      <PrimaryButton type="submit" disabled={busy || code.trim().length < 4}>{busy ? 'Joining…' : 'Join crew'}</PrimaryButton>
    </form>
    <div className={styles.secondaryActions}><button type="button" className={styles.secondaryButton} onClick={() => navigate('CreateCrew')}><Plus size={16} />Start my own crew</button></div>
    <div className={styles.stickyAction}><button type="button" className={styles.secondaryButton} onClick={() => navigate('Main')}>Skip for now</button></div>
  </div></main>;
}

/** Today's to-dos. Each one earns points; finishing them keeps the streak alive. */
function DailyChecklist({ progress: p, navigate }) {
  const items = [
    { key: 'checkin', label: 'Check in for today', hint: '+10 points, +5 with a photo', done: p.today_checked_in, action: () => navigate('Camera') },
    { key: 'meal', label: p.today_meals ? `Meals logged · ${p.today_meals}` : 'Log a meal', hint: '+5 points each', done: p.today_meals > 0, action: () => navigate('MealCapture') },
    { key: 'protein', label: `Protein ${p.today_protein} / ${p.protein_target} g`, hint: '+10 points when you hit it', done: p.today_protein >= p.protein_target, action: () => navigate('MealCapture') },
    { key: 'move', label: 'Move: a battle or a counted set', hint: '+15 points a battle', done: p.today_moved, action: () => navigate('RoyaleHub') },
  ];
  const done = items.filter((i) => i.done).length;
  const span = Math.max(1, p.next_level - p.level_floor);
  const pct = Math.min(100, Math.round(((p.points - p.level_floor) / span) * 100));
  return <section className={styles.checklist} aria-label="Today's checklist">
    <div className={styles.checklistHead}>
      <div><span className={styles.checklistEyebrow}>Today · {done} of {items.length} done</span><strong>{done === items.length ? 'All done. See you tomorrow.' : 'Your daily checklist'}</strong></div>
      <div className={styles.levelBadge} title={`${p.points} points`}><b>Lv {p.level}</b><small>+{p.today_points} today</small></div>
    </div>
    <div className={styles.levelBar} role="progressbar" aria-label="Progress to next level" aria-valuenow={pct} aria-valuemin={0} aria-valuemax={100}><i style={{ width: `${pct}%` }} /></div>
    <span className={styles.levelHint}>{p.points} points · {p.next_level - p.points} to level {p.level + 1}</span>
    <ul className={styles.checklistItems}>{items.map((item) => <li key={item.key}>
      <button type="button" onClick={item.action} className={item.done ? styles.checkDone : ''} aria-pressed={item.done}>
        <span className={styles.checkBox} aria-hidden="true">{item.done ? '✓' : ''}</span>
        <span className={styles.checkText}><b>{item.label}</b><small>{item.hint}</small></span>
        {!item.done && <span className={styles.checkGo} aria-hidden="true">›</span>}
      </button>
    </li>)}</ul>
  </section>;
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
  // Signed-out visitors go to the welcome screen instead of seeing placeholder numbers.
  useEffect(() => { if (t && t.signedIn === false) navigate('Onboarding'); }, [t]); // eslint-disable-line react-hooks/exhaustive-deps
  if (!live) {
    return <main className={[styles.page, styles.lightPage, styles.dashboardPage].join(' ')}><div className={styles.dashboard}>
      {t?.error
        ? <section className={styles.todayError} role="alert"><h2>We couldn't load today</h2><p>Check your connection and try again.</p><button type="button" onClick={() => window.location.reload()}>Try again</button></section>
        : <div className={styles.todaySkeleton} aria-busy="true" aria-label="Loading today"><i /><i /><i /><i /></div>}
    </div></main>;
  }
  const weekState = (index) => { if (!live) return index < 3 ? styles.weekComplete : index === 3 ? styles.weekToday : ''; const d = t.week[index]; return d.done ? styles.weekComplete : d.today ? styles.weekToday : ''; };
  const streak = live ? t.streak : 23;
  const sessionGoal = live ? t.sessionGoal : 6;
  const sessions = live ? t.sessions : 4;
  return <main className={[styles.page, styles.lightPage, styles.dashboardPage].join(' ')}><div className={styles.dashboard}>
    <header className={styles.todayHeader}><div className={styles.profileHello}><span className={styles.profileAvatar} style={live && t.avatar ? { backgroundImage: `url(${t.avatar})`, backgroundSize: 'cover', color: 'transparent' } : undefined}>{live ? t.initial : 'S'}</span><div><span>{live ? t.dateLabel : new Date().toLocaleDateString([], { weekday: 'long', day: 'numeric', month: 'short' })}</span><h1>{live ? `${t.greeting}, ${t.name}` : 'Welcome to Showup'}</h1></div></div><IconButton label="Crew activity" onClick={() => navigate('CrewFeed')}><Bell size={19} strokeWidth={1.8} /></IconButton></header>
    <section className={styles.streakCard} aria-label={`Current streak: ${streak} days`}><img src={asset('icon_flame.png')} alt="" /><span className={styles.cardEyebrow}>Current streak</span><strong>{streak}<small> {streak === 1 ? 'day' : 'days'}</small></strong><div className={styles.weekDots}>{week.map((day, index) => <span key={index}><i>{day}</i><b className={weekState(index)} /></span>)}</div><button type="button" className={styles.checkinSlider} onClick={() => navigate('Camera')}><span><ScanLine size={19} /></span><b>{live && t.checkedInToday ? `Checked in · day ${streak} · make a Day Card` : `Slide to check in · ${live ? t.todaySplit : 'Push'}${live && /day$/i.test(t.todaySplit) ? '' : ' day'}`}</b><span aria-hidden="true">›››</span></button></section>
    <section className={styles.quoteCard} aria-label="Daily quote"><span className={styles.quoteGlyph}>“</span><div className={styles.quoteCopy}><p>{quote?.quote || (quoteState === 'loading' ? 'Loading today’s reminder…' : 'Today’s quote is unavailable right now.')}</p><span>{quote ? `— ${quote.author}` : 'DAILY QUOTE'}</span></div><nav aria-label="Progress links"><a href="/journey">Journey <ArrowRight size={14} /></a><a href="/meals">Meals <ArrowRight size={14} /></a></nav></section>
    <div className={styles.todayHeading}><h2>Today</h2><button type="button" onClick={() => window.location.assign('/journey')}>See journey</button></div>
    {live && t.progress && <DailyChecklist progress={t.progress} navigate={navigate} />}
    <div className={styles.todayMetrics}><button type="button" className={styles.metricCard} onClick={() => navigate('Nutrition')}><span>Protein <small>{live ? (t.proteinLeft ? `${t.proteinLeft} g left` : 'target hit') : '46 g left'}</small></span><strong>{live ? t.protein : 84} <small>/ {live ? t.proteinTarget : 130} g</small></strong><i className={styles.metricProgress}><b style={{ width: `${live ? Math.min(100, Math.round((t.protein / t.proteinTarget) * 100)) : 65}%` }} /></i></button><button type="button" className={styles.metricCard} onClick={() => navigate('Progress')}><span>This week <small>Goal {sessionGoal}</small></span><strong>{sessions} <small>{sessions === 1 ? 'session' : 'sessions'}</small></strong><i className={styles.sessionProgress}>{Array.from({ length: sessionGoal }, (_, i) => i + 1).map((x) => <b key={x} className={x <= sessions ? styles.sessionDone : ''} />)}</i></button></div>
    <button type="button" className={styles.royaleBanner} onClick={() => navigate('Lobby')}><span className={styles.royaleIcon}><Zap size={20} /></span><span className={styles.royaleText}><small>Rep Royale · {live && t.challenge ? <>today <i />{t.challenge.hoursLeft}h left</> : 'live crew battles'}</small><b>{live && t.challenge ? `${t.challenge.title}${t.challenge.best != null ? ` · crew best ${t.challenge.best}` : ''}` : live ? 'Start a battle with your crew' : '60s squats · crew best 51'}</b></span><span className={styles.battleButton}>Battle</span></button>
    <button type="button" className={styles.crewBanner} onClick={() => navigate(live && t.crewName ? 'SessionPlan' : live ? 'Crew' : 'Buddy')}><img src={asset('crew.jpg')} alt="" /><span><b>{live ? (t.crewName ? `${t.crewName}${t.plan ? ` · ${t.plan.time}` : ''}` : 'Find your crew') : 'Gym Bros · 6:30 PM'}</b><small>{live ? (t.plan ? (t.plan.others.length ? `${t.plan.others.slice(0, 2).join(' and ')} ${t.plan.others.length === 1 ? 'is' : 'are'} in` : 'Be the first in') : t.crewName ? 'No session planned yet' : 'Start one or join with a code') : 'Rahul and Ameen are in'}</small></span><span className={styles.crewOnline}><i />{live ? (t.plan ? `${t.plan.going} in` : '') : '3 in'}</span></button>
    <nav className={styles.tabBar} aria-label="Main navigation"><button type="button" aria-current="page" aria-label="Today" className={styles.tabActive}><House size={21} /></button><button type="button" aria-label="Royale" onClick={() => navigate('RoyaleHub')}><Zap size={21} /></button><button type="button" aria-label="Check in" className={styles.tabCheckin} onClick={() => navigate('Camera')}><Plus size={24} /></button><button type="button" aria-label="Crew" onClick={() => navigate('Crew')}><Users size={21} /></button><button type="button" aria-label="Profile" onClick={() => navigate('Profile')}><span className={styles.profileGlyph}>{live ? t.initial : 'S'}</span></button></nav>
  </div></main>;
}

function CameraPage({ navigate, style, setStyle, side, setSide, timerOn, setTimerOn, notify, today }) {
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
    <Header back="Main" navigate={navigate} title={today?.signedIn && !today.error ? `Day ${today.nextDay} check-in` : 'Check-in'} detail={today?.signedIn && !today.error ? `${today.todaySplit === 'Rest' ? 'Rest day' : `${today.todaySplit} day`} · ${today.timeLabel}` : 'Today'} dark right={<IconButton dark label="Flip camera" onClick={() => setSide(side === '1×' ? '0.5×' : '1×')}><RotateCw size={18} /></IconButton>} />
    <div className={[styles.cameraPreview, !background ? styles.cameraClean : ''].filter(Boolean).join(' ')} style={background ? { backgroundImage: 'url("' + asset(background) + '")' } : undefined}>
      <img className={styles.cameraAthlete} src={asset('athlete_cutout.png')} alt="Example mirror check-in framing" />
      <div className={styles.frameGuide} aria-hidden="true" /><span className={styles.cameraPill}><i />Body in frame</span><span className={styles.zoomPill}>{side === '1×' ? '0.5×　1×' : '0.5×　1×'}</span>
      <p className={styles.privacyPill}><ShieldCheck size={16} />Your photo is never edited. Only the background behind you changes.</p>
    </div>
    <div className={styles.styleChoices} aria-label="Day Card background">{stylesList.map((item) => <button key={item} type="button" onClick={() => setStyle(item)} aria-pressed={style === item} className={style === item ? styles.styleSelected : ''}>{item}</button>)}</div>
    <div className={styles.cameraControls}>{today?.lastPhotoUrl ? <button type="button" aria-label="Your last check-in" className={styles.lastCardThumb} onClick={() => window.location.assign('/journey')}><img src={today.lastPhotoUrl} alt="" /></button> : <span className={styles.lastCardThumb} aria-hidden="true" style={{ visibility: 'hidden' }} />}<input ref={photoInput} type="file" accept="image/*" capture="environment" aria-label="Take or choose your check-in photo" style={{ display: 'none' }} onChange={(event) => { capturePhoto(event.target.files?.[0]); event.target.value = ''; }} /><button type="button" aria-label="Take photo" className={styles.shutter} onClick={() => photoInput.current?.click()}><span /></button><IconButton dark label={timerOn ? 'Turn timer off' : 'Turn timer on'} onClick={() => setTimerOn(!timerOn)}><Timer size={19} /></IconButton></div>
    <p className={styles.cameraFootnote}>Mirror selfie or front camera · {timerOn ? '3 s timer' : 'timer off'}</p>
  </div></main>;
}

function RepVerifyPage({ navigate, reps, setReps, onComplete, onSkip, saving, today }) {
  const [demo, setDemo] = useState(false);
  const [cameraStatus, setCameraStatus] = useState('starting');
  const [slow, setSlow] = useState(false);
  const done = reps >= 10;
  useEffect(() => {
    setDemo(new URLSearchParams(window.location.search).get('demo') === '1');
    const timer = window.setTimeout(() => setSlow(true), 20000);
    return () => window.clearTimeout(timer);
  }, []);
  const canSkip = !done && (cameraStatus === 'error' || (slow && reps === 0));
  const recordRep = () => setReps((value) => Math.min(10, value + 1));
  const dayLabel = today?.signedIn && !today.error ? `Day ${today.nextDay}` : 'today';
  return <main className={[styles.page, styles.darkPage, styles.verifyPage].join(' ')}><div className={styles.verifyScreen}>
    <Header back="Camera" navigate={navigate} title="Earn your check-in" detail={`10 squats to unlock ${dayLabel}`} dark />
    <div className={styles.repCamera}><PoseCamera exercise="squat" reps={reps} target={10} demo={demo} onRep={recordRep} onDemoRep={recordRep} onStatus={setCameraStatus} /></div>
    <div className={styles.repMetrics}><div><span>Depth</span><b>Thighs near parallel</b></div><div><span>Rep pace</span><b>Steady, not rushed</b></div></div>
    <p className={styles.repPrivacy}><ShieldCheck size={16} />Your crew only sees reps the camera counted. Half reps don't count.</p>
    <div className={styles.repBottom}>{done
      ? <PrimaryButton light disabled={saving} onClick={onComplete}>{saving ? 'Saving check-in…' : 'Make my Day Card'}</PrimaryButton>
      : canSkip
        ? <div style={{ display: 'grid', gap: 8, width: '100%' }}><span>{cameraStatus === 'error' ? 'No camera? You can still check in.' : 'Camera not seeing you? You can still check in.'}</span><PrimaryButton light disabled={saving} onClick={onSkip}>{saving ? 'Saving check-in…' : 'Skip rep check and check in'}</PrimaryButton></div>
        : <span>{plural(10 - reps, 'more rep')} to unlock your Day Card</span>}</div>
  </div></main>;
}

function DayCardPage({ navigate, style, setStyle, notify, today, reps, photo }) {
  const background = style === 'poster' ? 'bg_pink.jpg' : style === 'sprint' ? 'bg_violet.jpg' : null;
  const live = today?.signedIn && !today.error;
  const day = live ? Math.max(1, today.checkedInToday ? today.streak : today.nextDay) : null;
  const split = live ? today.todaySplit : null;
  const title = split && split !== 'Rest' ? `${split} day, done` : 'Showed up today';
  const image = photo || today?.todayPhotoUrl || null;
  const dateLabel = new Date().toLocaleDateString([], { weekday: 'short', day: 'numeric', month: 'short' });
  const saveCard = async () => {
    if (navigator.share) { try { await navigator.share({ title: 'My Showup Day Card', text: `${day ? `Day ${day} · ` : ''}${title}` }); return; } catch { return; } }
    notify('Open the Day Card editor to save it as an image.');
  };
  return <main className={[styles.page, styles.dayCardPage].join(' ')}><div className={styles.dayCardScreen}>
    <Header back="Main" navigate={navigate} title="Day Card" dark right={<IconButton dark label="Share Day Card" onClick={saveCard}><Share2 size={18} /></IconButton>} />
    <article className={styles.dayCardArtwork} aria-label={`Preview: ${day ? `Day ${day}, ` : ''}${title}`}><div className={styles.artPhoto} style={background ? { backgroundImage: 'url("' + asset(background) + '")' } : undefined}>{image ? <img src={image} alt="Your check-in photo" style={{ objectFit: 'cover', width: '100%', height: '100%' }} /> : null}{day && <span className={styles.artDay}>Day {day}</span>}<span className={styles.artDate}>{dateLabel}</span></div><div className={styles.artTitle}><strong>{title}</strong><span>{live && today.crewName ? today.crewName : 'Showup'}</span></div><div className={styles.ticketPerforation} aria-hidden="true" /><div className={styles.artMetrics}><div><span>Time</span><b>{live ? today.timeLabel : '—'}</b></div><div><span>Reps counted</span><b>{reps > 0 ? reps : 'Not checked'}</b></div><div><span>Streak</span><b>{live ? plural(Math.max(1, today.checkedInToday ? today.streak : today.nextDay), 'day') : '—'}</b></div><div><span>Crew</span><b>{live && today.crewName ? plural(today.crewOthers.length + 1, 'member') : 'Solo'}</b></div></div><div className={styles.barcode}><span>{Array.from({ length: 34 }, (_, index) => <i key={index} style={{ width: [1, 2, 3][index % 3] }} />)}</span><small>#{String(day || 0).padStart(4, '0')}</small></div></article>
    <div className={styles.cardStyleSwitch} role="group" aria-label="Day Card style">{[['poster', 'Poster'], ['sprint', 'Sprint'], ['clean', 'Clean']].map(([id, label]) => <button key={id} type="button" aria-pressed={style === id} className={style === id ? styles.selected : ''} onClick={() => setStyle(id)}>{label}</button>)}</div>
    <div className={styles.dayCardActions}><IconButton dark label="Edit and save your Day Card" onClick={() => window.location.assign('/daycard')}><ImageDown size={19} /></IconButton><PrimaryButton onClick={() => navigate('Posted')}><span className={styles.sendBubble}><Share2 size={17} /></span>{live && today.crewName ? `Show ${today.crewName}` : 'Done'} <span className={styles.slideArrows}>›››</span></PrimaryButton></div>
  </div></main>;
}

function PostedPage({ navigate, today, reps, photo }) {
  const live = today?.signedIn && !today.error;
  const day = live ? Math.max(1, today.checkedInToday ? today.streak : today.nextDay) : null;
  const crew = live ? today.crewName : null;
  const others = live ? today.crewOthers : [];
  const image = photo || today?.todayPhotoUrl || null;
  const othersLine = others.length ? (others.length <= 2 ? others.join(' and ') : `${others.slice(0, 2).join(', ')} and ${plural(others.length - 2, 'other')}`) : '';
  return <main className={[styles.page, styles.lightPage, styles.postedPage].join(' ')}><div className={styles.narrowPage}>
    <div className={styles.closeHeader}><span /><IconButton label="Close" onClick={() => navigate('Main')}><X size={18} /></IconButton></div>
    <div className={styles.postedArtwork}><img src={asset('bg_violet.jpg')} alt="" />{image && <img className={styles.postedAthlete} src={image} alt={day ? `Your Day ${day} check-in` : 'Your check-in'} style={{ objectFit: 'cover', borderRadius: 18 }} />}{day && <span>Day {day}</span>}<b>{reps > 0 ? `${plural(reps, 'rep')} counted` : 'Checked in'}</b></div>
    <Heading centered title={crew ? `Shared with ${crew}` : 'Saved to your journey'} detail={crew ? (othersLine ? `${othersLine} will see it in the crew feed.` : 'Your crew will see it in the feed.') : 'Start or join a crew so friends see your check-ins.'} />
    {day && <div className={styles.streakSummary}><img src={asset('icon_flame.png')} alt="" /><div><strong>{plural(day, 'day')} streak</strong><span>Come back tomorrow to keep it going</span></div><b>+1</b></div>}
    <div className={styles.postedActions}><Link href="/daycard" style={{ minHeight: 48, border: '1px solid #e8e8e6', borderRadius: 24, background: '#fff', color: '#0a0a0a', display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 8, fontSize: 14, fontWeight: 600, textDecoration: 'none' }}><ImageDown size={17} />Edit and share your Day Card</Link>{crew ? <PrimaryButton onClick={() => navigate('RoyaleHub')}><Zap size={18} />Challenge your crew to a battle</PrimaryButton> : <PrimaryButton onClick={() => navigate('Crew')}><Users size={18} />Find a crew</PrimaryButton>}<button type="button" onClick={() => navigate('Main')}>Back to Today</button></div>
  </div></main>;
}

function NotificationsPage({ navigate }) {
  // Activity lives in the crew feed; this route forwards there so nothing here is made up.
  useEffect(() => { navigate('CrewFeed'); }, [navigate]);
  return null;
}
