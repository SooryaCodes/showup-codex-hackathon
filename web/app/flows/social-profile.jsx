'use client';

import EventsMap, { distanceKm } from '../../components/EventsMap';
import { useEffect, useRef, useState } from 'react';
import {
  ArrowLeft, ArrowRight, CalendarDays, Check, ChevronRight, Clock3, Copy,
  Flame, MapPin, MessageCircle, MoreHorizontal, Plus, Send, Settings2,
  Share2, ShieldCheck, UserRound, UserRoundPlus, UsersRound,
  House, X, Zap,
} from 'lucide-react';
import styles from './social-profile.module.css';
import { createSupabaseBrowserClient } from '../../lib/supabase/client';
import {
  useSocialData, photoUrl, initials, timeAgo, clockTime, dateTile,
  joinActivity, leaveActivity, hostActivity, sendCrewMessage, loadHeadToHead,
} from '../../lib/social/data';
import { dicebear } from '../../lib/avatar';
const plural = (n, one, many = one + 's') => `${n} ${n === 1 ? one : many}`;

const A = '/assets/';
const SPLITS = {
  PPL: ['Push', 'Pull', 'Legs', 'Push', 'Pull', 'Legs', 'Rest'],
  'Upper/Lower': ['Upper', 'Lower', 'Rest', 'Upper', 'Lower', 'Run', 'Rest'],
  'Full body': ['Full', 'Rest', 'Full', 'Rest', 'Full', 'Run', 'Rest'],
};
const GOALS = { build_muscle: 'Building muscle', lose_fat: 'Losing fat', get_fit: 'Getting fitter', stay_consistent: 'Staying consistent' };
const PLAN_NAMES = { PPL: 'Push, pull & legs', 'Upper/Lower': 'Upper & lower body', 'Full body': 'Full body' };
const CAT_DOT = { Runs: '#5EA8FF', Combat: '#D36BFF', Turf: '#FFB23F', Gym: '#5B3BFF', Yoga: '#14B87A' };

function crewSlug(name) {
  const base = name.normalize('NFKD').replace(/[̀-ͯ]/g, '').toLowerCase()
    .replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '').slice(0, 39).replace(/-+$/g, '') || 'crew';
  return `${base}-${crypto.randomUUID().replaceAll('-', '').slice(0, 6)}`;
}
async function getSignedInClient() {
  const supabase = createSupabaseBrowserClient();
  if (!supabase) throw new Error('Supabase is not configured.');
  const { data } = await supabase.auth.getUser();
  if (!data?.user) throw new Error('Sign in is needed for this.');
  return { supabase, user: data.user };
}
async function getActiveCrewInvite(supabase, crewId) {
  const { data, error } = await supabase.from('crew_invites').select('code')
    .eq('crew_id', crewId).is('revoked_at', null).gt('expires_at', new Date().toISOString())
    .order('created_at', { ascending: false }).limit(1).maybeSingle();
  if (error) throw error;
  return data?.code ?? null;
}
async function createCrewInvite(supabase, crewId, userId) {
  const existing = await getActiveCrewInvite(supabase, crewId);
  if (existing) return existing;
  const { data, error } = await supabase.from('crew_invites').insert({ crew_id: crewId, created_by: userId }).select('code').single();
  if (error) throw error;
  return data.code;
}
async function shareText(title, text, toast) {
  try {
    if (navigator.share) await navigator.share({ title, text });
    else { await navigator.clipboard.writeText(text); toast('Copied'); }
  } catch { /* share sheet dismissed */ }
}
const dayLabel = (iso) => new Date(iso).toLocaleDateString([], { weekday: 'short', day: 'numeric', month: 'short' });

/* ---------- primitives ---------- */
function IconButton({ label, children, onClick, dark = false, className = '' }) {
  return <button type="button" aria-label={label} className={`${styles.iconButton} ${dark ? styles.iconDark : ''} ${className}`} onClick={onClick}>{children}</button>;
}
function Header({ title, subtitle, back, right, centered = false }) {
  return <header className={`${styles.header} ${centered ? styles.headerCentered : ''}`}>
    {back ? <IconButton label="Back" onClick={back}><ArrowLeft /></IconButton> : <span className={styles.headerSpacer} />}
    <div className={styles.headerTitle}><strong>{title}</strong>{subtitle && <span>{subtitle}</span>}</div>
    {right || <span className={styles.headerSpacer} />}
  </header>;
}
function Avatar({ children, tone = '', src = null }) {
  const style = src ? { backgroundImage: `url(${src})`, backgroundSize: 'cover', backgroundPosition: 'center', color: 'transparent' } : undefined;
  return <span className={`${styles.avatar} ${tone ? styles[tone] : ''}`} style={style}>{children}</span>;
}
function MemberAvatar({ m, tone = '' }) {
  return <Avatar tone={m?.isMe && !tone ? 'avatarViolet' : tone} src={photoUrl(m?.avatar_url) || dicebear(m?.user_id || m?.display_name)}>{initials(m?.display_name)}</Avatar>;
}
function TabBar({ active = 'Crew', navigate }) {
  const tabs = [['Today', House, 'Main'], ['Royale', Zap, 'RoyaleHub'], ['Check in', Plus, 'Camera'], ['Crew', UsersRound, 'Crew'], ['Profile', UserRound, 'Profile']];
  return <nav className={styles.tabbar} aria-label="Main navigation">{tabs.map(([label, Icon, id], i) =>
    <button type="button" key={label} aria-label={label} aria-current={active === label ? 'page' : undefined}
      className={`${styles.tab} ${active === label ? styles.tabActive : ''} ${i === 2 ? styles.tabCheck : ''}`} onClick={() => navigate(id)}><Icon size={20} strokeWidth={1.8} /></button>)}</nav>;
}
function ScreenFrame({ children, className = '', footer, tabbar, activeTab, navigate }) {
  return <section className={`${styles.screen} ${className}`}><div className={styles.content}>{children}</div>
    {footer && <div className={styles.footer}>{footer}</div>}{tabbar && <TabBar active={activeTab} navigate={navigate} />}</section>;
}
function Segmented({ values, value, onChange, className = '' }) {
  return <div className={`${styles.segmented} ${className}`}>{values.map((v) => <button type="button" key={v} className={value === v ? styles.segmentSelected : ''} onClick={() => onChange(v)}>{v}</button>)}</div>;
}

/* ---------- signed-out / loading / no-crew states ---------- */
function Gate({ social, navigate, activeTab = 'Crew', title, needsCrew = false, render }) {
  if (social.status === 'signed-out') {
    return <ScreenFrame tabbar activeTab={activeTab} navigate={navigate}>
      <header className={styles.pageHeading}><div><span className={styles.eyebrow}>Showup</span><h1>{title}</h1></div></header>
      <section className={styles.dataCard}><div className={styles.sectionTitle}>Sign in to see your crew</div>
        <p className={styles.muted}>Your crew, streaks and battles sync to your account. Want to look around first? The demo account has a month of real data.</p>
        <div className={styles.buttonRow}><button className={styles.buttonSecondary} onClick={() => navigate('SignIn')}>Sign in</button><button className={styles.buttonDark} onClick={() => navigate('Onboarding')}>Try the demo</button></div></section>
    </ScreenFrame>;
  }
  if (social.status !== 'ready' || !social.data) {
    return <ScreenFrame tabbar activeTab={activeTab} navigate={navigate}>
      <header className={styles.pageHeading}><div><span className={styles.eyebrow}>{social.status === 'error' ? 'Could not load' : '\u00a0'}</span><h1>{title}</h1></div></header>
      {social.status === 'error'
        ? <section className={styles.dataCard}><p className={styles.muted}>{social.error?.message || 'Something went wrong.'}</p><button className={styles.buttonDarkSmall} onClick={social.reload}>Retry</button></section>
        : <div className={styles.skeletonStack} aria-busy="true" aria-label="Loading"><i style={{ height: 300, borderRadius: 28 }} /><i style={{ height: 150 }} /><i style={{ height: 44, width: '70%' }} /></div>}
    </ScreenFrame>;
  }
  if (needsCrew && !social.data.crew) {
    return <ScreenFrame tabbar activeTab={activeTab} navigate={navigate}>
      <header className={styles.pageHeading}><div><span className={styles.eyebrow}>No crew yet</span><h1>Crew</h1></div></header>
      <section className={styles.dataCard}><img src="/art/empty-crew.jpg" alt="" style={{ width: 160, height: 160, objectFit: 'contain', display: 'block', margin: '0 auto' }} /><div className={styles.sectionTitle}>Training is easier with a crew</div>
        <p className={styles.muted}>Start a crew and share the code, or join friends with theirs. Crews see each other's check-ins, battle live and keep each other honest.</p>
        <div className={styles.buttonRow}><button className={styles.buttonSecondary} onClick={() => navigate('Members')}>Join with code</button><button className={styles.buttonDark} onClick={() => navigate('CreateCrew')}>Start a crew</button></div></section>
      <button className={styles.createCrewLink} onClick={() => navigate('Discover')}>Find people near you <ArrowRight /></button>
    </ScreenFrame>;
  }
  return render(social.data);
}

/* ---------- Crew home ---------- */
function Crew({ navigate, toast, social, openMember }) {
  return <Gate social={social} navigate={navigate} title="Crew" needsCrew render={({ crew, members, plan }) => {
    const going = new Set(plan?.activity_participants?.map((p) => p.user_id) ?? []);
    const missing = members.filter((m) => !m.checked_in_today && !m.isMe);
    const isToday = plan && new Date(plan.starts_at).toDateString() === new Date().toDateString();
    return <ScreenFrame tabbar activeTab="Crew" navigate={navigate} className={styles.crewScreen}>
      <div className={styles.crewGrid}>
        <header className={styles.pageHeading}><div><span className={styles.eyebrow}>Crew · {plural(members.length, 'member')}</span><h1>{crew.name}</h1></div><IconButton label="Members and invite" onClick={() => navigate('Members')}><UserRoundPlus /></IconButton></header>
        <section className={styles.crewHero}>
          <div className={styles.heroTop}>
            <div><span className={styles.heroMeta}>{plan ? `${isToday ? 'Tonight' : new Date(plan.starts_at).toLocaleDateString([], { weekday: 'short' })} · ${clockTime(plan.starts_at)}` : 'No session planned'}</span><h2>{plan?.title || 'Plan a session'}</h2><span className={styles.heroMeta}>{plan?.location_name || crew.description || ''}</span></div>
            <strong className={styles.goingCount}>{plan ? going.size : members.filter((m) => m.checked_in_today).length}<small>/{members.length}</small></strong>
          </div>
          <div className={styles.heroMembers}>{members.map((m) => {
            const isIn = plan ? going.has(m.user_id) : m.checked_in_today;
            return <button type="button" className={`${styles.heroMember} ${styles.heroMemberButton}`} key={m.user_id} onClick={() => (m.isMe ? navigate('Profile') : openMember(m.user_id))} aria-label={`${m.isMe ? 'Your profile' : `${m.display_name}'s profile`}, ${isIn ? 'in' : 'not in yet'}`}><MemberAvatar m={m} tone={isIn ? 'avatarOnDark' : 'avatarDim'} /><span>{m.isMe ? 'You' : m.display_name}</span><span className={`${styles.status} ${isIn ? styles.statusOnDark : ''}`}><i className={isIn ? styles.dotViolet : styles.dotGrey} />{isIn ? 'In' : plan ? 'No reply' : 'Not yet'}</span></button>;
          })}</div>
          <div className={styles.buttonRow}>
            <button className={styles.outlineDark} disabled={!missing.length} onClick={() => toast(`Nudged ${missing.map((m) => m.display_name).join(' and ')}`)}>{missing.length ? `Nudge ${missing.length}` : 'All checked in'}</button>
            <button className={styles.buttonLight} onClick={() => navigate('Lobby')}><Zap size={16} />Start a battle</button>
          </div>
        </section>
        <section className={styles.crewStreaks}>
          <div className={styles.sectionHeading}><h2>Streaks</h2><button className={styles.textAction} onClick={() => navigate('Leaderboard')}>See all</button></div>
          <div className={styles.streakCard}><img className={styles.streakFlame} src={`${A}icon_flame.png`} alt="3D flame, streak leader" />{[...members].sort((a, b) => (b.streak || 0) - (a.streak || 0)).slice(0, 3).map((m, i) => <button type="button" className={`${styles.streakRow} ${styles.streakRowButton}`} key={m.user_id} onClick={() => (m.isMe ? navigate('Profile') : openMember(m.user_id))}><span className={styles.rank}>{i + 1}</span><span className={m.isMe ? styles.semibold : ''}>{m.isMe ? 'You' : m.display_name}</span><strong>{m.streak}<small> {m.streak === 1 ? 'day' : 'days'}</small></strong></button>)}</div>
        </section>
        <nav className={styles.crewLinks} aria-label="Crew sections">{[['Feed', 'CrewFeed'], ['Chat', 'CrewChat'], ['Plan', 'SessionPlan'], ['Promise', 'Pact'], ['Discover', 'Discover']].map(([label, id]) => <button key={id} onClick={() => navigate(id)}>{label}</button>)}</nav>
      </div>
    </ScreenFrame>;
  }} />;
}

function CrewFeed({ navigate, toast, social, openMember }) {
  const [boosted, setBoosted] = useState({});
  return <Gate social={social} navigate={navigate} title="Feed" needsCrew render={({ members, feed }) => {
    const me = members.find((m) => m.isMe);
    const missing = members.find((m) => !m.checked_in_today && !m.isMe);
    const who = (id, name) => (id === me?.user_id ? 'You' : name);
    return <ScreenFrame tabbar activeTab="Crew" navigate={navigate}>
      <Header title="Feed" back={() => navigate('Crew')} right={<div className={styles.headerPills}><button className={styles.pillSelected}>Feed</button><button onClick={() => navigate('CrewChat')}>Chat</button><button onClick={() => navigate('SessionPlan')}>Plan</button></div>} />
      {!me?.checked_in_today && <button className={styles.postPrompt} onClick={() => navigate('Camera')}><span>Post today's Day Card</span><span className={styles.circleDark}><Plus /></span></button>}
      {missing && <div className={styles.nudgeCard}><MemberAvatar m={missing} /><div className={styles.grow}><strong>{missing.display_name} hasn't checked in</strong><span>{missing.last_check_in ? `Last check-in ${timeAgo(missing.last_check_in)}` : 'No check-ins yet'}</span></div><button className={styles.buttonDarkSmall} onClick={() => toast(`Nudged ${missing.display_name}`)}>Nudge</button></div>}
      {feed.length === 0 && <section className={styles.dataCard}><p className={styles.muted}>No check-ins this week yet. Be the first.</p></section>}
      {feed.map((f) => (f.kind === 'battle'
        ? <button key={`b-${f.item_id}-${f.user_id}`} className={styles.battleFeed} onClick={() => navigate('RoyaleHub')}><span className={styles.battleIcon}><Zap /></span><span className={styles.grow}><strong>{who(f.user_id, f.display_name)} won a battle</strong><small>{f.title} · {f.detail}</small></span><ChevronRight /></button>
        : <article className={styles.feedCard} key={`c-${f.item_id}-${f.user_id}`}>
          <div className={styles.feedHead}><button type="button" className={styles.feedWho} aria-label={f.user_id === me?.user_id ? "Your profile" : `${f.display_name}'s profile`} onClick={() => (f.user_id === me?.user_id ? navigate('Profile') : openMember(f.user_id))}><MemberAvatar m={members.find((m) => m.user_id === f.user_id)} /></button><div className={styles.grow}><strong>{who(f.user_id, f.display_name)}</strong><span>{f.title} · {timeAgo(f.at)}</span></div><IconButton label="More options" onClick={() => toast('Reported posts go to the crew owner')}><MoreHorizontal /></IconButton></div>
          {f.photo_path && <button className={styles.dayCard} aria-label={f.user_id === me?.user_id ? 'Open your journey' : `Open ${f.display_name}'s profile`} onClick={() => (f.user_id === me?.user_id ? window.location.assign('/journey') : openMember(f.user_id))}><img className={styles.dayCardBg} src={photoUrl(f.photo_path)} alt={`${f.display_name}'s check-in photo`} style={{ objectFit: 'cover' }} /><strong>DAY<br />{f.value}</strong><span>{f.detail || 'Checked in'}</span></button>}
          <div className={styles.feedActions}><button aria-pressed={!!boosted[f.item_id]} onClick={() => setBoosted((b) => ({ ...b, [f.item_id]: !b[f.item_id] }))}><Flame />{boosted[f.item_id] ? 'Boosted' : 'Boost'}</button><span className={styles.grow} /><span>{clockTime(f.at)}</span></div>
        </article>))}
    </ScreenFrame>;
  }} />;
}

function CrewChat({ navigate, toast, social, user }) {
  const [draft, setDraft] = useState('');
  const [sending, setSending] = useState(false);
  const endRef = useRef(null);
  const count = social.data?.messages?.length ?? 0;
  useEffect(() => { endRef.current?.scrollIntoView({ block: 'end' }); }, [count]);
  return <Gate social={social} navigate={navigate} title="Chat" needsCrew render={({ crew, members, messages }) => {
    const byId = Object.fromEntries(members.map((m) => [m.user_id, m]));
    const send = async (event) => {
      event.preventDefault();
      const text = draft.trim();
      if (!text || sending) return;
      setSending(true);
      try {
        const msg = await sendCrewMessage(social.supabase, crew.id, user.id, text);
        social.patch((d) => (d.messages.some((m) => m.id === msg.id) ? d : { ...d, messages: [...d.messages, msg] }));
        setDraft('');
      } catch (error) { toast(error?.message || 'Message not sent'); } finally { setSending(false); }
    };
    let lastDay = '';
    return <ScreenFrame className={styles.chatScreen} footer={<form className={styles.composer} onSubmit={send}><IconButton label="Start a battle" onClick={() => navigate('Lobby')}><Plus /></IconButton><label className={styles.srOnly} htmlFor="crew-message">Message</label><input id="crew-message" value={draft} onChange={(e) => setDraft(e.target.value)} placeholder="Message the crew" maxLength={1000} /><button className={styles.sendButton} aria-label="Send" type="submit" disabled={sending}><Send /></button></form>}>
      <Header title={crew.name} subtitle={`${plural(members.length, 'member')} · live`} back={() => navigate('Crew')} right={<IconButton label="Crew members" onClick={() => navigate('Members')}><UsersRound /></IconButton>} />
      <div className={styles.chatMessages}>
        {messages.length === 0 && <span className={styles.dayLabel}>Say hi to your crew</span>}
        {messages.map((m) => {
          const day = new Date(m.created_at).toDateString();
          const label = day !== lastDay ? (day === new Date().toDateString() ? 'Today' : dayLabel(m.created_at)) : null;
          lastDay = day;
          const author = byId[m.user_id];
          let bubble;
          if (m.kind === 'buddy') bubble = <div className={styles.buddyMessage}><img src={`${A}icon_chat.png`} alt="Buddy" /><div><small>Buddy</small><p>{m.body}</p></div></div>;
          else if (m.kind === 'battle') bubble = <button className={styles.battleInvite} onClick={() => navigate('RoyaleHub')}><span className={styles.battleIcon}><Zap /></span><span className={styles.grow}><strong>{m.body}</strong><small>{clockTime(m.created_at)}</small></span><b>Open</b></button>;
          else if (m.user_id === user?.id) bubble = <p className={styles.outgoing}>{m.body}</p>;
          else bubble = <div className={styles.incoming}><MemberAvatar m={author} /><div><small>{author?.display_name || 'Crew mate'} · {clockTime(m.created_at)}</small><p>{m.body}</p></div></div>;
          return <div key={m.id}>{label && <span className={styles.dayLabel}>{label}</span>}{bubble}</div>;
        })}
        <div ref={endRef} />
      </div>
    </ScreenFrame>;
  }} />;
}

function SessionPlan({ navigate, toast, social, user }) {
  const [busy, setBusy] = useState(false);
  return <Gate social={social} navigate={navigate} title="Plan" needsCrew render={({ crew, members, plan }) => {
    const going = new Set(plan?.activity_participants?.map((p) => p.user_id) ?? []);
    const iAmIn = going.has(user?.id);
    const inList = members.filter((m) => going.has(m.user_id));
    const outList = members.filter((m) => !going.has(m.user_id));
    const toggle = async () => {
      if (!plan) { navigate('HostActivity'); return; }
      setBusy(true);
      try {
        if (iAmIn) await leaveActivity(social.supabase, plan.id, user.id); else await joinActivity(social.supabase, plan.id, user.id);
        await social.reload();
        toast(iAmIn ? 'You dropped out' : "You're in");
      } catch (e) { toast(e?.message || 'Could not update'); } finally { setBusy(false); }
    };
    return <ScreenFrame className={styles.planScreen} footer={<div className={styles.buttonRow}><button className={styles.buttonSecondary} disabled={!outList.length} onClick={() => toast(`Nudged ${outList.map((m) => m.display_name).join(', ')}`)}>Nudge the rest</button><button className={styles.buttonDark} disabled={busy} onClick={toggle}>{!plan ? 'Plan a session' : iAmIn ? "Can't make it" : "I'm in"}</button></div>}>
      <Header title="Plan" subtitle={`${crew.name} · ${dayLabel(plan?.starts_at || new Date().toISOString())}`} back={() => navigate('Crew')} />
      <section className={styles.planHero}><div><span>{plan?.title || 'Nothing planned yet'}</span><strong>{plan ? clockTime(plan.starts_at) : '—'}</strong><span><MapPin />{plan?.location_name || 'Pick a place'}</span></div><div className={styles.going}><span>Going</span><div>{inList.map((m) => <MemberAvatar key={m.user_id} m={m} />)}</div></div></section>
      <section className={styles.attendanceCard}>{[['In', inList], ['No reply', outList]].map(([label, people]) => <div className={styles.attendanceGroup} key={label}><div className={styles.attendanceTitle}><strong><i className={label === 'In' ? styles.dotViolet : styles.dotGrey} />{label}</strong><span>{people.length} of {members.length}</span></div><div className={styles.avatarStack}>{people.map((m) => <span key={m.user_id}><MemberAvatar m={m} />{m.isMe ? 'You' : m.display_name}</span>)}</div></div>)}</section>
      <div className={styles.noteCard}><MessageCircle /><span>Crew plans are crew-only activities. Anyone in the crew can host one.</span><button onClick={() => navigate('HostActivity')}>Host</button></div>
    </ScreenFrame>;
  }} />;
}

function Members({ navigate, toast, user, social, openMember }) {
  const [joinCode, setJoinCode] = useState('');
  const [joining, setJoining] = useState(false);
  const [joinMessage, setJoinMessage] = useState('');
  const [inviteBusy, setInviteBusy] = useState(false);
  const [code, setCode] = useState(null);
  const crew = social.data?.crew;
  const members = social.data?.members ?? [];
  // Show the invite code right away for owners and admins (reuse the active one or make one).
  useEffect(() => {
    if (!user || !crew || code || (crew.role !== 'owner' && crew.role !== 'admin')) return undefined;
    let alive = true;
    (async () => {
      try {
        const { supabase, user: u } = await getSignedInClient();
        const c = (await getActiveCrewInvite(supabase, crew.id)) || await createCrewInvite(supabase, crew.id, u.id);
        if (alive && c) setCode(c);
      } catch { /* the Copy button still works */ }
    })();
    return () => { alive = false; };
  }, [user, crew?.id, crew?.role]); // eslint-disable-line react-hooks/exhaustive-deps
  const inviteAction = async (mode) => {
    if (!user) { navigate('SignIn'); return; }
    if (!crew) { toast('Create a crew or join one first.'); return; }
    if (crew.role !== 'owner' && crew.role !== 'admin') { toast('Ask a crew owner for an invite code.'); return; }
    setInviteBusy(true);
    try {
      const { supabase, user: u } = await getSignedInClient();
      const c = code || await createCrewInvite(supabase, crew.id, u.id);
      setCode(c);
      const text = `Join ${crew.name} on Showup with invite code ${c}`;
      if (mode === 'share' && navigator.share) await navigator.share({ title: `Join ${crew.name}`, text });
      else { await navigator.clipboard.writeText(c); toast('Invite code copied'); }
    } catch (error) { if (error?.name !== 'AbortError') toast(error?.message || 'Could not create the invite code.'); } finally { setInviteBusy(false); }
  };
  const join = async (event) => {
    event.preventDefault();
    const c = joinCode.trim().toUpperCase();
    if (!/^[A-Z0-9]{4,24}$/.test(c)) { setJoinMessage('Enter a valid invite code.'); return; }
    if (!user) { navigate('SignIn'); return; }
    setJoining(true); setJoinMessage('Joining crew…');
    try {
      const { supabase } = await getSignedInClient();
      const { error } = await supabase.rpc('join_crew', { p_invite_code: c });
      if (error) throw error;
      await social.reload();
      toast('Joined the crew');
      navigate('Crew');
    } catch (error) { setJoinMessage(error?.message || 'That invite code could not be redeemed.'); } finally { setJoining(false); }
  };
  const checkedIn = members.filter((m) => m.checked_in_today).length;
  return <ScreenFrame tabbar activeTab="Crew" navigate={navigate}>
    <Header title="Members" subtitle={crew ? `${crew.name} · ${plural(members.length, 'person', 'people')}` : 'No crew yet'} back={() => navigate('Crew')} right={<IconButton label="Invite member" onClick={() => inviteAction('share')}><UserRoundPlus /></IconButton>} />
    {crew && <section className={styles.inviteCard}><span className={styles.inviteIcon}><UserRoundPlus /></span><div className={styles.grow}><strong>Invite to {crew.name}</strong><span>{code ? `Invite code ${code}` : crew.role === 'member' ? 'Ask a crew owner for an invite code.' : 'Create a shareable code for your crew.'}</span><div className={styles.inlineButtons}><button disabled={inviteBusy} onClick={() => inviteAction('copy')}><Copy />{inviteBusy ? 'Working…' : 'Copy code'}</button><button disabled={inviteBusy} onClick={() => inviteAction('share')}><Share2 />Share</button></div></div></section>}
    <section className={styles.dataCard}><div className={styles.sectionTitle}>Join a crew</div><form className={styles.inlineButtons} onSubmit={join}><input className={styles.textInput} aria-label="Crew invite code" autoCapitalize="characters" maxLength={24} value={joinCode} onChange={(e) => setJoinCode(e.target.value.toUpperCase())} placeholder="Enter invite code" /><button className={styles.buttonDarkSmall} disabled={joining}>{joining ? 'Joining…' : 'Join'}</button></form><p className={styles.muted} role="status">{joinMessage || (!user ? 'Sign in to join a crew.' : 'Invite codes are case-insensitive.')}</p></section>
    {members.length > 0 && <>
      <div className={styles.sectionHeading}><h2>Today</h2><span>{checkedIn} checked in</span></div>
      <section className={styles.memberList}>{members.map((m) => <button className={styles.memberRow} key={m.user_id} onClick={() => (m.isMe ? navigate('Profile') : openMember(m.user_id))}><MemberAvatar m={m} /><span className={styles.grow}><strong>{m.isMe ? 'You' : m.display_name}</strong><small>{m.role === 'member' ? '' : `${m.role[0].toUpperCase()}${m.role.slice(1)} · `}{m.streak ? `${m.streak}-day streak` : 'No streak yet'}</small></span><span className={styles.memberStatus}><i className={m.checked_in_today ? styles.dotViolet : styles.dotGrey} />{m.checked_in_today ? `In · ${clockTime(m.last_check_in)}` : m.last_check_in ? timeAgo(m.last_check_in) : 'New'}</span><ChevronRight /></button>)}</section>
    </>}
    <button className={styles.createCrewLink} onClick={() => navigate('CreateCrew')}>Start another crew <ArrowRight /></button>
  </ScreenFrame>;
}

function MemberProfile({ navigate, toast, social, memberId }) {
  const [h2h, setH2h] = useState(null);
  const members = social.data?.members ?? [];
  const m = members.find((x) => x.user_id === memberId) || members.find((x) => !x.isMe);
  useEffect(() => {
    if (!social.supabase || !m?.user_id) return;
    loadHeadToHead(social.supabase, m.user_id).then(setH2h).catch(() => setH2h(null));
  }, [social.supabase, m?.user_id]);
  return <Gate social={social} navigate={navigate} title="Member" needsCrew render={({ crew, feed }) => {
    if (!m) return <ScreenFrame><Header title="Member" back={() => navigate('Members')} /><p className={styles.muted}>Member not found.</p></ScreenFrame>;
    const cards = feed.filter((f) => f.kind === 'checkin' && f.user_id === m.user_id && f.photo_path).slice(0, 3);
    const total = h2h?.battles || 0;
    return <ScreenFrame footer={<div className={styles.buttonRow}><button className={styles.buttonSecondary} onClick={() => toast(`Nudged ${m.display_name}`)}>Nudge</button><button className={styles.buttonDark} onClick={() => navigate('Lobby')}><Zap />Challenge to battle</button></div>}>
      <Header title={m.display_name} subtitle={`${crew.name} · ${m.role}`} back={() => navigate('Members')} />
      <section className={styles.memberHero}><MemberAvatar m={m} tone="avatarLarge" /><div><h1>{m.display_name}</h1><span>@{m.handle || 'athlete'} · {m.latest_caption || 'Showing up'}</span></div></section>
      <section className={styles.statsThree}>{[[m.streak, 'day streak'], [m.total_reps.toLocaleString(), 'reps counted'], [m.battles_won, 'battles won']].map(([n, l]) => <div key={l}><strong>{n}</strong><span>{l}</span></div>)}</section>
      <section className={styles.dataCard}><div className={styles.sectionTitle}>Head to head</div>{total
        ? <><div className={styles.headToHead}><span>You <b>{h2h.my_wins}</b></span><small>{total} battles</small><span>{m.display_name} <b>{h2h.their_wins}</b></span></div><div className={styles.battleDots}>{Array.from({ length: total }, (_, i) => <i className={i < h2h.their_wins ? styles.dotViolet : styles.dotGrey} key={i} />)}</div><span className={styles.muted}>Last: {h2h.last_exercise} · {m.display_name} {h2h.their_reps}, you {h2h.my_reps} · {timeAgo(h2h.last_at)}</span></>
        : <span className={styles.muted}>You haven't battled yet.</span>}</section>
      <section className={styles.dataCard}><div className={styles.sectionTitle}>This week</div><div className={styles.headToHead}><span>Sessions <b>{m.week_sessions}</b></span><span>Reps <b>{m.week_reps}</b></span></div></section>
      {cards.length > 0 && <section className={styles.dataCard}><div className={styles.sectionTitle}>Recent Day Cards</div><div className={styles.recentCards}>{cards.map((c) => <button key={c.item_id} onClick={() => navigate('CrewFeed')}><img src={photoUrl(c.photo_path)} alt="" style={{ objectFit: 'cover' }} /><span>{new Date(c.at).toLocaleDateString([], { day: 'numeric', month: 'short' })}</span></button>)}</div></section>}
    </ScreenFrame>;
  }} />;
}

function Pact({ navigate, toast, social }) {
  const [signed, setSigned] = useState(false);
  const target = 4;
  return <Gate social={social} navigate={navigate} title="Pact" needsCrew render={({ members }) => {
    const done = members.filter((m) => m.week_sessions >= target).length;
    return <ScreenFrame footer={<button className={styles.buttonDarkFull} onClick={() => { setSigned(true); toast('You made the promise'); }}>{signed ? 'Promise made' : 'Make the promise'}</button>}>
      <Header title="Crew promise" subtitle="Resets every Sunday night" back={() => navigate('Crew')} />
      <section className={styles.pactHero}><span>The rule</span><h1>{target} sessions a week, each.</h1><div className={styles.pactDivider} /><div><span><small>The stake</small><strong>Losers buy the crew shakes</strong></span><img src={`${A}icon_shaker.png`} alt="3D protein shaker" /></div></section>
      <div className={styles.sectionHeading}><h2>This week</h2><span>{done} of {members.length} done</span></div>
      <section className={styles.pactPeople}>{members.map((m) => {
        const count = Math.min(target, m.week_sessions);
        return <div className={styles.pactPerson} key={m.user_id}><MemberAvatar m={m} /><strong>{m.isMe ? 'You' : m.display_name}</strong><div className={styles.sessionDots}>{Array.from({ length: target }, (_, i) => <span className={i < count ? styles.dotViolet : styles.dotGrey} key={i}>{i < count ? <Check /> : null}</span>)}</div><span>{count >= target ? 'Done' : `${target - count} to go`}</span></div>;
      })}</section>
      <div className={styles.noteCard}><ShieldCheck /><span>Sessions only count when reps are verified by the camera.</span></div>
    </ScreenFrame>;
  }} />;
}

function Leaderboard({ navigate, toast, social }) {
  const [period, setPeriod] = useState('All time');
  const [metric, setMetric] = useState('Streak');
  return <Gate social={social} navigate={navigate} title="Leaderboard" needsCrew render={({ crew, members }) => {
    const value = (m) => (metric === 'Streak' ? m.streak : metric === 'Reps' ? (period === 'This week' ? m.week_reps : m.total_reps) : m.battles_won);
    const unit = metric === 'Streak' ? 'days' : metric === 'Reps' ? 'reps' : 'wins';
    const rows = [...members].sort((a, b) => value(b) - value(a));
    const [leader, ...rest] = rows;
    const myRank = rows.findIndex((m) => m.isMe) + 1;
    const me = rows[myRank - 1];
    const share = () => shareText(`${crew.name} leaderboard`, rows.map((m, i) => `${i + 1}. ${m.display_name} — ${value(m)} ${unit}`).join('\n'), toast);
    return <ScreenFrame tabbar activeTab="Crew" navigate={navigate}>
      <Header title="Leaderboard" subtitle={crew.name} back={() => navigate('Crew')} right={<IconButton label="Share leaderboard" onClick={share}><Share2 /></IconButton>} />
      <Segmented values={['All time', 'This week']} value={period} onChange={setPeriod} className={styles.scopeSegments} />
      <div className={styles.metricPills}>{['Streak', 'Reps', 'Battles'].map((item) => <button className={metric === item ? styles.metricSelected : ''} key={item} onClick={() => setMetric(item)}>{item}</button>)}</div>
      {leader && <section className={styles.leaderCard}><img src={`${A}icon_crown.png`} alt="3D crown for first place" /><span>1st · {crew.name}</span><strong>{leader.isMe ? 'You' : leader.display_name}</strong><b>{value(leader).toLocaleString()}<small> {unit}</small></b></section>}
      <section className={styles.rankList}>{rest.map((r, i) => <div className={styles.rankItem} key={r.user_id}><span>{i + 2}</span><MemberAvatar m={r} /><span className={styles.grow}><strong>{r.isMe ? 'You' : r.display_name}</strong><small>@{r.handle || 'athlete'}</small></span><b>{value(r).toLocaleString()}</b></div>)}</section>
      {me && <section className={`${styles.rankItem} ${styles.youRank}`}><span>{myRank}</span><MemberAvatar m={me} tone="avatarViolet" /><span className={styles.grow}><strong>You</strong><small>Counted by camera</small></span><b>{value(me).toLocaleString()}</b></section>}
    </ScreenFrame>;
  }} />;
}

function CreateCrew({ navigate, toast, social, user }) {
  const [name, setName] = useState('');
  const [days, setDays] = useState([true, true, true, true, true, true, false]);
  const [saving, setSaving] = useState(false);
  const [feedback, setFeedback] = useState(user ? 'You can invite people with a code once it is created.' : 'Sign in to create a crew.');
  const submit = async () => {
    const clean = name.trim();
    if (!clean || clean.length > 80) { setFeedback('Choose a crew name between 1 and 80 characters.'); return; }
    if (!user) { navigate('SignIn'); return; }
    setSaving(true); setFeedback('Saving your crew…');
    try {
      const { supabase, user: u } = await getSignedInClient();
      const { data: created, error } = await supabase.from('crews').insert({ owner_id: u.id, name: clean, slug: crewSlug(clean) }).select('id').single();
      if (error) throw error;
      try { await createCrewInvite(supabase, created.id, u.id); } catch { /* invite can be made from Members */ }
      await social.reload();
      toast(`${clean} is ready — share the code from Members`);
      navigate('Members');
    } catch (error) { setFeedback(error?.message || 'Could not save this crew.'); } finally { setSaving(false); }
  };
  return <ScreenFrame className={styles.formScreen} footer={<button className={styles.buttonDarkFull} disabled={saving} onClick={submit}>{saving ? 'Creating…' : 'Create crew'}</button>}>
    <Header title="Create a crew" subtitle="Up to 8 people" back={() => navigate('Crew')} />
    <div className={styles.coverArt}><img src={`${A}crew.jpg`} alt="Illustration of three friends high-fiving" /></div>
    <label className={styles.fieldLabel} htmlFor="crew-name">Crew name</label><input className={styles.textInput} id="crew-name" maxLength={80} value={name} onChange={(e) => setName(e.target.value)} placeholder="e.g. Gym Bros" /><p className={styles.muted} role="status">{feedback}</p>
    <div className={styles.fieldLabel}>Usual training days</div><div className={styles.dayPicker}>{['M', 'T', 'W', 'T', 'F', 'S', 'S'].map((d, i) => <button aria-label={['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'][i]} aria-pressed={days[i]} className={days[i] ? styles.dayOn : ''} key={i} onClick={() => setDays((prev) => prev.map((v, index) => (index === i ? !v : v)))}>{d}</button>)}</div>
  </ScreenFrame>;
}

const CATEGORY_ART = { Runs: 'runs', Combat: 'combat', Turf: 'turf', Gym: 'gym', Yoga: 'yoga' };
const categoryArt = (category) => `/art/cover-${CATEGORY_ART[category] || 'runs'}.jpg`;

/* ---------- Discover ---------- */
function Discover({ navigate, social, openActivity, toast }) {
  const [filter, setFilter] = useState('All');
  const [view, setView] = useState('Map');
  const [myLocation, setMyLocation] = useState(null);
  const locate = () => {
    if (!navigator.geolocation) { toast?.('Your browser cannot share your location.'); return; }
    navigator.geolocation.getCurrentPosition(
      (pos) => setMyLocation([pos.coords.latitude, pos.coords.longitude]),
      () => toast?.('Allow location access to see activities near you.'),
      { enableHighAccuracy: false, timeout: 8000, maximumAge: 300000 },
    );
  };
  return <Gate social={social} navigate={navigate} title="Discover" render={({ activities: raw }) => {
    const activities = myLocation
      ? raw.map((a) => Number.isFinite(a.latitude) ? { ...a, distance_km: Math.round(distanceKm(myLocation, [a.latitude, a.longitude]) * 10) / 10 } : a)
      : raw;
    const list = filter === 'All' ? activities : activities.filter((a) => a.category === filter);
    const featured = activities.find((a) => a.featured) || activities[0];
    const area = activities.find((a) => a.area)?.area;
    return <ScreenFrame tabbar activeTab="Crew" navigate={navigate}>
      <header className={styles.pageHeading}><div><span className={styles.eyebrow}>{area ? `Near ${area} · ` : ''}coming up</span><h1>Discover</h1></div><button className={styles.hostButton} onClick={() => navigate('HostActivity')}><Plus />Host</button></header>
      <div className={styles.filterRow}>{['All', 'Runs', 'Combat', 'Turf', 'Gym', 'Yoga'].map((f) => <button className={filter === f ? styles.filterActive : ''} key={f} onClick={() => setFilter(f)}>{f}</button>)}</div>
      <div role="tablist" aria-label="Show activities as" style={{ display: 'flex', gap: 4, padding: 4, borderRadius: 999, background: '#f4f4f3', alignSelf: 'flex-start' }}>
        {['Map', 'List'].map((v) => <button key={v} role="tab" aria-selected={view === v} onClick={() => setView(v)} style={{ height: 36, padding: '0 18px', borderRadius: 999, border: 0, font: '600 13px Inter, system-ui', background: view === v ? '#0a0a0a' : 'transparent', color: view === v ? '#fff' : '#0a0a0a' }}>{v}</button>)}
      </div>
      {view === 'Map' && <EventsMap activities={list} onOpen={openActivity} myLocation={myLocation} onLocate={locate} />}
      {view === 'List' && featured && filter === 'All' && <section className={styles.featuredActivity}>
        <div className={styles.featuredImage}><img src={photoUrl(featured.cover_path) || categoryArt(featured.category)} alt="" style={{ objectFit: 'cover' }} /><span>Featured</span></div>
        <div className={styles.ticketLine}><i /><i /></div>
        <div className={styles.featuredCopy}><h2>{featured.title}</h2><span>{dayLabel(featured.starts_at)} · {clockTime(featured.starts_at)}{featured.distance_km != null ? ` · ${featured.distance_km} km away` : ''}</span>
          <div className={styles.activityProgress}><div><span>{featured.going} of {featured.spots} going</span><span>{featured.left} spots left</span><i><b style={{ width: `${Math.min(100, (featured.going / featured.spots) * 100)}%` }} /></i></div><button onClick={() => openActivity(featured.id)}>{featured.joined ? 'Going' : 'Join'}</button></div></div>
      </section>}
      <div className={styles.sectionHeading}><h2>Coming up</h2><span>{list.length} {list.length === 1 ? 'activity' : 'activities'}</span></div>
      {list.length === 0 && <section className={styles.dataCard}><img src="/art/empty-crew.jpg" alt="" style={{ width: 140, height: 140, objectFit: 'contain', display: 'block', margin: '0 auto 8px' }} /><p className={styles.muted} style={{ textAlign: 'center' }}>Nothing here yet. Host the first one.</p></section>}
      <section className={styles.activityList}>{list.map((a) => {
        const t = dateTile(a.starts_at);
        return <div className={styles.activityRow} key={a.id}><div className={styles.dateTile}><span>{t.dow}</span><strong>{t.day}</strong></div><div className={styles.grow} role="button" tabIndex={0} style={{ cursor: 'pointer' }} onClick={() => openActivity(a.id)} onKeyDown={(e) => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); openActivity(a.id); } }} aria-label={`Open ${a.title}`}><strong>{a.title}</strong><span><i style={{ background: CAT_DOT[a.category] || '#5B3BFF' }} />{clockTime(a.starts_at)}{a.distance_km != null ? ` · ${a.distance_km} km` : ''} · {a.left} spots{a.visibility === 'crew' ? ' · crew' : ''}</span></div><button onClick={() => openActivity(a.id)}>{a.joined ? 'Going' : 'Join'}</button></div>;
      })}</section>
    </ScreenFrame>;
  }} />;
}

function ActivityDetail({ navigate, toast, social, user, activityId }) {
  const [busy, setBusy] = useState(false);
  return <Gate social={social} navigate={navigate} title="Activity" render={({ activities }) => {
    const a = activities.find((x) => x.id === activityId) || activities[0];
    if (!a) return <ScreenFrame><Header title="Activity" back={() => navigate('Discover')} /><p className={styles.muted}>This activity has ended.</p></ScreenFrame>;
    const toggle = async () => {
      setBusy(true);
      try {
        if (a.joined) await leaveActivity(social.supabase, a.id, user.id);
        else { if (a.left <= 0) throw new Error('No spots left'); await joinActivity(social.supabase, a.id, user.id); }
        await social.reload();
        toast(a.joined ? 'You left this activity' : "You're going");
      } catch (e) { toast(e?.message || 'Could not update'); } finally { setBusy(false); }
    };
    const share = () => shareText(a.title, `${a.title} — ${dayLabel(a.starts_at)}, ${clockTime(a.starts_at)} at ${a.location_name || a.area}. Join on Showup.`, toast);
    return <ScreenFrame className={styles.detailScreen} footer={<div className={styles.buttonRow}><button className={styles.buttonSecondary} onClick={share}>Share</button><button className={styles.buttonDark} disabled={busy} onClick={toggle}><UserRoundPlus />{a.joined ? 'Leave' : 'Join'}</button></div>}>
      <Header title="Activity" subtitle={`Discover · ${a.area || 'near you'}`} back={() => navigate('Discover')} right={<IconButton label="Share activity" onClick={share}><Share2 /></IconButton>} />
      <div className={styles.activityHeroImage}><img src={photoUrl(a.cover_path) || categoryArt(a.category)} alt="" style={{ objectFit: 'cover' }} /><span><Zap />{a.category}{a.fee_inr ? ` · ₹${a.fee_inr}` : ' · free'}</span></div>
      <div className={styles.activityTitle}><h1>{a.title}</h1><div><Avatar src={dicebear(a.host_label || a.host_id)}>{initials(a.host_label)}</Avatar><span>Hosted by <b>{a.host_label || 'a Showup member'}</b></span></div></div>
      {a.description && <p className={styles.muted}>{a.description}</p>}
      <section className={styles.detailGrid}>{[['When', `${dayLabel(a.starts_at)} · ${clockTime(a.starts_at)}`], ['Entry', a.fee_inr ? `₹${a.fee_inr}` : 'Free'], ['Spots', `${a.going} of ${a.spots} filled`], ['Meet at', a.location_name || '—']].map(([label, value]) => <div key={label}><span>{label}</span><strong>{value}</strong>{label === 'Spots' && <i><b style={{ width: `${Math.min(100, (a.going / a.spots) * 100)}%` }} /></i>}</div>)}</section>
      <div className={styles.goingRow}><span>{a.going} going{a.joined ? ' · including you' : ''}</span></div>
      {a.location_name && <a className={styles.mapCard} href={`https://www.google.com/maps/search/?api=1&query=${encodeURIComponent(`${a.location_name}, ${a.area || ''}`)}`} target="_blank" rel="noreferrer"><svg viewBox="0 0 350 92" preserveAspectRatio="none" aria-hidden="true"><path d="M0 70 C60 60 90 30 150 34 S260 70 350 40" /><path d="M40 0 L70 92 M210 0 L240 92" /><path d="M60 64 C110 48 140 36 190 40 S260 56 300 46" /></svg><span><MapPin />Open in Maps · {a.location_name}</span></a>}
    </ScreenFrame>;
  }} />;
}

function HostActivity({ navigate, toast, social, user, openActivity }) {
  const types = { Run: 'Runs', 'Gym session': 'Gym', Football: 'Turf', 'Open mat': 'Combat', Yoga: 'Yoga' };
  const tomorrow = new Date(Date.now() + 86400e3);
  const pad = (n) => String(n).padStart(2, '0');
  const [type, setType] = useState('Run');
  const [spots, setSpots] = useState(12);
  const [visibility, setVisibility] = useState('Public');
  const [title, setTitle] = useState('');
  const [date, setDate] = useState(`${tomorrow.getFullYear()}-${pad(tomorrow.getMonth() + 1)}-${pad(tomorrow.getDate())}`);
  const [time, setTime] = useState('18:30');
  const [location, setLocation] = useState('');
  const [busy, setBusy] = useState(false);
  const publish = async () => {
    if (!user) { navigate('SignIn'); return; }
    if (!title.trim()) { toast('Give it a title'); return; }
    const starts = new Date(`${date}T${time}`);
    if (Number.isNaN(starts.getTime()) || starts < new Date()) { toast('Pick a time in the future'); return; }
    const crewOnly = visibility === 'Crew only';
    if (crewOnly && !social.data?.crew) { toast('Join a crew to host crew-only'); return; }
    setBusy(true);
    try {
      const id = await hostActivity(social.supabase, user.id, {
        title: title.trim(), category: types[type], starts_at: starts.toISOString(), location_name: location.trim() || null, spots,
        visibility: crewOnly ? 'crew' : 'public', crew_id: crewOnly ? social.data.crew.id : null,
        host_label: social.data?.profile?.display_name || null,
      });
      await social.reload();
      toast('Activity published');
      openActivity(id);
    } catch (e) { toast(e?.message || 'Could not publish'); } finally { setBusy(false); }
  };
  const field = (label, node, icon = null) => <label className={styles.fieldGroup}><span>{label}</span><div className={styles.inputWrap}>{icon}{node}</div></label>;
  return <ScreenFrame className={styles.formScreen} footer={<button className={styles.buttonDarkFull} disabled={busy} onClick={publish}>{busy ? 'Publishing…' : 'Publish activity'}</button>}>
    <Header title="Host an activity" subtitle="Public or crew only" back={() => navigate('Discover')} />
    <div className={styles.fieldGroup}><span>Type</span><div className={styles.typePicker}>{Object.keys(types).map((v) => <button className={type === v ? styles.typeSelected : ''} key={v} onClick={() => setType(v)}>{v}</button>)}</div></div>
    {field('Title', <input aria-label="Title" value={title} maxLength={120} onChange={(e) => setTitle(e.target.value)} placeholder="Sunday 5K, all paces" />)}
    <div className={styles.twoFields}>{field('Date', <input aria-label="Date" type="date" value={date} onChange={(e) => setDate(e.target.value)} />, <CalendarDays />)}{field('Time', <input aria-label="Time" type="time" value={time} onChange={(e) => setTime(e.target.value)} />, <Clock3 />)}</div>
    {field('Location', <input aria-label="Location" value={location} maxLength={160} onChange={(e) => setLocation(e.target.value)} placeholder="Add a meeting point" />, <MapPin />)}
    <div className={styles.twoFields}>
      <div className={styles.fieldGroup}><span>Spots</span><div className={styles.stepper}><button aria-label="Fewer spots" onClick={() => setSpots((n) => Math.max(2, n - 1))}>−</button><strong>{spots}</strong><button aria-label="More spots" onClick={() => setSpots((n) => Math.min(500, n + 1))}>+</button></div></div>
      <div className={styles.fieldGroup}><span>Who can join</span><Segmented values={['Public', 'Crew only']} value={visibility} onChange={setVisibility} /></div>
    </div>
  </ScreenFrame>;
}

/* ---------- Profile, Pro, Settings ---------- */
function Profile({ navigate, user, social }) {
  return <Gate social={social} navigate={navigate} title="Profile" activeTab="Profile" render={({ stats, profile, crew }) => {
    const name = profile?.display_name || user?.displayName || 'You';
    const split = SPLITS[profile?.split] || SPLITS.PPL;
    const diff = stats?.start_weight && stats?.current_weight ? Number(stats.current_weight) - Number(stats.start_weight) : null;
    const sub = [GOALS[profile?.goal], profile?.target_weight_kg ? `to ${profile.target_weight_kg} kg` : null, crew?.name].filter(Boolean).join(' · ');
    const rows = [['Journey', plural(stats?.photo_days ?? 0, 'photo'), '/journey'], ['Transformation reel', 'Make a video', '/journey?reel=1'], ['Streak history', `best ${plural(stats?.best_streak ?? 0, 'day')}`, '/journey?streak=1'], ['Meals', 'History', '/meals'], ['What Buddy knows', 'Memory', 'BuddyMemory']];
    return <ScreenFrame tabbar activeTab="Profile" navigate={navigate}>
      <header className={styles.profileHead}><Avatar tone="avatarProfile" src={photoUrl(profile?.avatar_url) || dicebear(user?.id)}>{initials(name)}</Avatar><div className={styles.grow}><h1>{name}</h1><span>{sub || user?.email}</span></div><IconButton label="Settings" onClick={() => navigate('Settings')}><Settings2 /></IconButton></header>
      <section className={styles.statsThree}>{[[stats?.streak ?? 0, 'Day streak'], [stats?.check_ins ?? 0, 'Check-ins'], [stats?.protein_days ?? 0, 'Protein goal days']].map(([n, label]) => <div key={label}><strong>{n}</strong><span>{label}</span></div>)}</section>
      <section className={styles.statsThree}>{[[(stats?.verified_reps ?? 0).toLocaleString(), 'Reps counted'], [`${stats?.battles_won ?? 0}/${stats?.battles_played ?? 0}`, 'Battles won'], [diff == null ? '—' : `${diff <= 0 ? '−' : '+'}${Math.abs(diff).toFixed(1)}`, 'kg since start']].map(([n, label]) => <div key={label}><strong>{n}</strong><span>{label}</span></div>)}</section>
      <section className={styles.weekCard}><div className={styles.sectionHeading}><h2>Your week</h2><span>{PLAN_NAMES[profile?.split] || 'Push, pull & legs'} · {profile?.days_per_week || 6} workouts</span></div><div className={styles.weekStrip}>{['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'].map((d, i) => <div key={d}><span>{d}</span><b className={styles[split[i] === 'Rest' ? 'light' : split[i] === 'Run' ? 'violet' : 'dark']}>{split[i]}</b></div>)}</div></section>
      <section className={styles.proCard}><img src={`${A}icon_chest.png`} alt="3D reward chest" /><strong>Showup Pro</strong><span>Reels, every card style, unlimited crews</span><div><b>₹149<small> / month</small></b><button onClick={() => navigate('Paywall')}>Try 7 days free</button></div></section>
      <section className={styles.profileRows}>{rows.map(([label, value, id]) => <button key={label} onClick={() => (id.startsWith('/') ? window.location.assign(id) : navigate(id))}><span>{label}</span><span>{value}<ChevronRight /></span></button>)}</section>
    </ScreenFrame>;
  }} />;
}

function Paywall({ navigate, toast }) {
  const [plan, setPlan] = useState('year');
  const features = [['Every Day Card style', 'Poster, Swiss, Type and new drops monthly'], ['Progress reels', 'Your Day Cards stitched into a shareable reel'], ['Rep Royale ranked', 'Ranked battles and custom crew challenges'], ['Buddy memory', 'Remembers your lifts, meals and crew']];
  return <ScreenFrame className={styles.paywallScreen} footer={<div className={styles.paywallFooter}><button onClick={() => toast('Payments open at launch — you are on the early-access list')}>Start 7-day free trial</button><p>Then {plan === 'year' ? '₹999 per year' : '₹149 per month'}. Cancel anytime in Settings.</p></div>}>
    <div className={styles.paywallTop}><IconButton label="Close" dark onClick={() => navigate('Profile')}><X /></IconButton><button onClick={() => toast('Nothing to restore yet')}>Restore</button></div>
    <div className={styles.proHeading}><div><span>Showup Pro</span><h1>Show up harder.</h1></div><img src={`${A}icon_chest.png`} alt="3D reward chest" /></div>
    <section className={styles.proFeatures}>{features.map(([title, sub]) => <div key={title}><span><Check /></span><p><strong>{title}</strong><small>{sub}</small></p></div>)}</section>
    <section className={styles.planOptions}>{[['year', 'Yearly', '₹83 / month, billed yearly', '₹999'], ['month', 'Monthly', 'Billed every month', '₹149']].map(([id, name, note, price]) => <button className={plan === id ? styles.planSelected : ''} key={id} onClick={() => setPlan(id)}><i className={plan === id ? styles.radioOn : ''} /><span><strong>{name}</strong><small>{note}</small></span>{id === 'year' && <b className={styles.saveBadge}>Save 44%</b>}<strong className={styles.planPrice}>{price}</strong></button>)}</section>
  </ScreenFrame>;
}

function readPrefs() {
  try { return JSON.parse(localStorage.getItem('showup:notify') || '[true,true,true]'); } catch { return [true, true, true]; }
}
function Settings({ navigate, toast, user, onSignOut, social }) {
  const [toggles, setToggles] = useState([true, true, true]);
  useEffect(() => { setToggles(readPrefs()); }, []);
  const change = (index) => setToggles((prev) => {
    const next = prev.map((v, i) => (i === index ? !v : v));
    try { localStorage.setItem('showup:notify', JSON.stringify(next)); } catch { /* storage unavailable */ }
    return next;
  });
  const profile = social.data?.profile;
  const [deleting, setDeleting] = useState(false);
  const deleteAccount = async () => {
    if (!user || profile?.is_demo) return;
    const ok = window.confirm('Delete your Showup account? Your check-ins, photos, meals and battles are removed for good. This cannot be undone.');
    if (!ok) return;
    setDeleting(true);
    try {
      const supabase = social.supabase;
      for (const folder of [user.id, `${user.id}/meals`]) {
        const { data: files } = await supabase.storage.from('progress').list(folder, { limit: 1000 });
        const paths = (files || []).filter((f) => f.id).map((f) => `${folder}/${f.name}`);
        if (paths.length) await supabase.storage.from('progress').remove(paths);
      }
      const { error } = await supabase.rpc('delete_my_account');
      if (error) throw error;
      await supabase.auth.signOut();
      toast('Your account was deleted.');
      navigate('Onboarding');
    } catch (e) {
      toast(e?.message || 'Could not delete your account. Try again.');
    } finally {
      setDeleting(false);
    }
  };
  // Settings reuses the setup screen in "edit" mode: it loads saved values and comes back here.
  const editPlan = () => { remember('showup:editPlan', '1'); navigate('Setup'); };
  const row = (label, value, action) => <button className={styles.settingsRow} key={label} onClick={action}><span>{label}</span><span>{value && <small>{value}</small>}<ChevronRight /></span></button>;
  return <ScreenFrame className={styles.settingsScreen} footer={<button className={styles.signOut} onClick={() => (user && onSignOut ? onSignOut() : navigate('SignIn'))}>{user ? 'Sign out' : 'Sign in'}</button>}>
    <Header title="Settings" back={() => navigate('Profile')} />
    <section className={styles.accountCard}><Avatar tone="avatarViolet" src={photoUrl(profile?.avatar_url) || dicebear(user?.id)}>{initials(profile?.display_name || user?.email)}</Avatar><span className={styles.grow}><strong>{profile?.display_name || user?.displayName || 'Not signed in'}</strong><small>{user?.email || 'Sign in to sync'}{profile?.is_demo ? ' · demo account' : ''}</small></span></section>
    <section className={styles.settingsGroup}><h2>Notifications</h2>{['Crew check-ins', 'Battle invites', 'Buddy nudges'].map((label, i) => <div className={styles.toggleRow} key={label}><span>{label}</span><button role="switch" aria-checked={toggles[i]} aria-label={label} className={`${styles.toggle} ${toggles[i] ? styles.toggleOn : ''}`} onClick={() => change(i)}><i /></button></div>)}</section>
    <section className={styles.settingsGroup}><h2>Camera and privacy</h2>{row('Rep counting', 'On device', () => toast('Pose detection runs on your device'))}{row('Video', 'Never uploaded', () => toast('Workout video never leaves your phone'))}{row('Day Card photos', 'Crew only', () => toast('Photos are visible to your crew only'))}</section>
    <section className={styles.settingsGroup}><h2>Training</h2>{row('Goal', GOALS[profile?.goal] || 'Not set', editPlan)}{row('Daily protein goal', profile?.protein_target_g ? `${profile.protein_target_g} g` : 'Not set', editPlan)}{row('Workout plan', PLAN_NAMES[profile?.split] ? `${PLAN_NAMES[profile.split]} · ${plural(profile?.days_per_week || 0, 'day')}` : 'Not set', editPlan)}{row('Buddy memory', '', () => navigate('BuddyMemory'))}</section>
    {user && !profile?.is_demo && <section className={styles.settingsGroup}><h2>Account</h2><button className={styles.settingsRow} onClick={deleteAccount} disabled={deleting} style={{ color: '#d92d20' }}><span>{deleting ? 'Deleting…' : 'Delete account'}</span><span><ChevronRight /></span></button></section>}
  </ScreenFrame>;
}

const routes = { crew: Crew, crewfeed: CrewFeed, crewchat: CrewChat, sessionplan: SessionPlan, members: Members, memberprofile: MemberProfile, pact: Pact, leaderboard: Leaderboard, createcrew: CreateCrew, discover: Discover, activitydetail: ActivityDetail, hostactivity: HostActivity, profile: Profile, paywall: Paywall, settings: Settings };
function remember(key, value) { try { sessionStorage.setItem(key, value); } catch { /* storage unavailable */ } }
function recall(key) { try { return sessionStorage.getItem(key); } catch { return null; } }

/** Route IDs are the exact design names, e.g. "Crew", "MemberProfile", "Paywall". */
export function SocialProfileScreen({ screen, navigate = () => {}, toast = () => {}, user = null, onSignOut = null }) {
  const key = String(screen || 'Crew').replace(/\.dc\.html$/i, '').replace(/[^a-z]/gi, '').toLowerCase();
  const View = routes[key] || Crew;
  const social = useSocialData(user);
  const [memberId, setMemberId] = useState(null);
  const [activityId, setActivityId] = useState(null);
  useEffect(() => { setMemberId(recall('showup:member')); setActivityId(recall('showup:activity')); }, []);
  const openMember = (id) => { setMemberId(id); remember('showup:member', id); navigate('MemberProfile'); };
  const openActivity = (id) => { setActivityId(id); remember('showup:activity', id); navigate('ActivityDetail'); };
  return <div className={styles.root}><View navigate={navigate} toast={toast} user={user} onSignOut={onSignOut} social={social} memberId={memberId} activityId={activityId} openMember={openMember} openActivity={openActivity} /></div>;
}
