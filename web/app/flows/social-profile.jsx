'use client';

import { useEffect, useMemo, useState } from 'react';
import {
  ArrowLeft, ArrowRight, CalendarDays, Check, ChevronRight, Clock3, Copy,
  Flame, MapPin, MessageCircle, MoreHorizontal, Plus, Send, Settings2,
  Share2, ShieldCheck, Sparkles, UserRound, UserRoundPlus, UsersRound,
  House, X, Zap,
} from 'lucide-react';
import styles from './social-profile.module.css';
import { createSupabaseBrowserClient } from '../../lib/supabase/client';

const A = '/assets/';

function crewSlug(name) {
  const base = name.normalize('NFKD').replace(/[\u0300-\u036f]/g, '').toLowerCase()
    .replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '').slice(0, 39).replace(/-+$/g, '') || 'crew';
  return `${base}-${crypto.randomUUID().replaceAll('-', '').slice(0, 6)}`;
}

async function getSignedInClient() {
  const supabase = createSupabaseBrowserClient();
  if (!supabase) throw new Error('Crew saving is unavailable until Supabase is configured.');
  const { data, error } = await supabase.auth.getUser();
  if (error) {
    if (error.name === 'AuthSessionMissingError' || /auth session missing/i.test(error.message || '')) {
      throw new Error('Sign in is needed to save or join a crew.');
    }
    throw error;
  }
  if (!data.user) throw new Error('Sign in is needed to save or join a crew.');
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
  const { data, error } = await supabase.from('crew_invites')
    .insert({ crew_id: crewId, created_by: userId }).select('code').single();
  if (error) throw error;
  return data.code;
}

async function fetchMyCrew(supabase, userId) {
  const { data: membership, error: memberError } = await supabase.from('crew_members')
    .select('crew_id,role').eq('user_id', userId).order('joined_at', { ascending: false }).limit(1).maybeSingle();
  if (memberError) throw memberError;
  if (!membership) return null;
  const { data: crew, error: crewError } = await supabase.from('crews').select('id,name,slug')
    .eq('id', membership.crew_id).single();
  if (crewError) throw crewError;
  let inviteCode = null;
  if (membership.role === 'owner' || membership.role === 'admin') {
    try { inviteCode = await getActiveCrewInvite(supabase, crew.id); } catch { /* Invite can be created on demand. */ }
  }
  return { ...crew, role: membership.role, inviteCode };
}
const crewMembers = [
  { init: 'S', name: 'You', status: 'In', in: true },
  { init: 'R', name: 'Rahul', status: 'In', in: true },
  { init: 'A', name: 'Ameen', status: 'In', in: true },
  { init: 'N', name: 'Nikhil', status: 'No reply', in: false },
  { init: 'J', name: 'Arjun', status: 'No reply', in: false },
];
const streakBoard = [{ rank: '1', name: 'Rahul', days: 41 }, { rank: '2', name: 'You', days: 23 }, { rank: '3', name: 'Ameen', days: 17 }];
const activities = [
  { dow: 'FRI', day: '12', name: 'Open mat, no-gi', meta: '7:00 PM · 3.4 km · 4 spots', dot: '#D36BFF', category: 'Combat' },
  { dow: 'SAT', day: '13', name: '5-a-side turf football', meta: '8:30 PM · 2.1 km · 2 spots', dot: '#FFB23F', category: 'Turf' },
  { dow: 'SUN', day: '14', name: 'Mobility + core', meta: '7:30 AM · 0.8 km · 9 spots', dot: '#5EA8FF', category: 'Runs' },
];
const week = [
  { dow: 'Mon', what: 'Push', tone: 'dark' }, { dow: 'Tue', what: 'Pull', tone: 'dark' },
  { dow: 'Wed', what: 'Legs', tone: 'dark' }, { dow: 'Thu', what: 'MMA', tone: 'light' },
  { dow: 'Fri', what: 'MMA', tone: 'light' }, { dow: 'Sat', what: 'Run', tone: 'violet' },
  { dow: 'Sun', what: 'MMA', tone: 'light' },
];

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
function Avatar({ children, tone = '' }) { return <span className={`${styles.avatar} ${tone ? styles[tone] : ''}`}>{children}</span>; }
function TabBar({ active = 'Crew', navigate }) {
  const tabs = [
    ['Today', House, 'Main'], ['Royale', Zap, 'RoyaleHub'], ['Check in', Plus, 'Camera'],
    ['Crew', UsersRound, 'Crew'], ['Profile', UserRound, 'Profile'],
  ];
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
function Crew({ navigate, toast }) {
  return <ScreenFrame tabbar activeTab="Crew" navigate={navigate} className={styles.crewScreen}>
    <div className={styles.crewGrid}>
      <header className={styles.pageHeading}><div><span className={styles.eyebrow}>Crew · 5 members</span><h1>Gym Bros</h1></div><IconButton label="Members and invite" onClick={() => navigate('Members')}><UserRoundPlus /></IconButton></header>
      <section className={styles.crewHero}>
        <div className={styles.heroTop}><div><span className={styles.heroMeta}>Tonight · 6:30 PM</span><h2>Push day</h2><span className={styles.heroMeta}>Iron Den, Thrissur</span></div><strong className={styles.goingCount}>3<small>/5</small></strong></div>
        <div className={styles.heroMembers}>{crewMembers.map((m) => <div className={styles.heroMember} key={m.name}><Avatar tone={m.in ? 'avatarOnDark' : 'avatarDim'}>{m.init}</Avatar><span>{m.name}</span><span className={`${styles.status} ${m.in ? styles.statusOnDark : ''}`}><i className={m.in ? styles.dotViolet : styles.dotGrey} />{m.status}</span></div>)}</div>
        <div className={styles.buttonRow}><button className={styles.outlineDark} onClick={() => toast('Nudged Nikhil and Arjun')}>Nudge 2</button><button className={styles.buttonLight} onClick={() => navigate('Lobby')}><Zap size={16} />Start a battle</button></div>
      </section>
      <section className={styles.crewStreaks}>
        <div className={styles.sectionHeading}><h2>Streaks</h2><button className={styles.textAction} onClick={() => navigate('Leaderboard')}>See all</button></div>
        <div className={styles.streakCard}><img className={styles.streakFlame} src={`${A}icon_flame.png`} alt="3D flame, streak leader" />{streakBoard.map((m, i) => <div className={styles.streakRow} key={m.name}><span className={styles.rank}>{m.rank}</span><span className={m.name === 'You' ? styles.semibold : ''}>{m.name}</span><strong>{m.days}<small> days</small></strong></div>)}</div>
      </section>
      <nav className={styles.crewLinks} aria-label="Crew sections">{[['Feed','CrewFeed'],['Chat','CrewChat'],['Plan','SessionPlan'],['Pact','Pact'],['Discover','Discover']].map(([label,id]) => <button key={id} onClick={() => navigate(id)}>{label}</button>)}</nav>
    </div>
  </ScreenFrame>;
}
function CrewFeed({ navigate, toast }) {
  return <ScreenFrame tabbar activeTab="Crew" navigate={navigate}>
    <Header title="Feed" back={() => navigate('Crew')} right={<div className={styles.headerPills}><button className={styles.pillSelected}>Feed</button><button onClick={() => navigate('CrewChat')}>Chat</button><button onClick={() => navigate('SessionPlan')}>Plan</button></div>} />
    <button className={styles.postPrompt} onClick={() => navigate('Camera')}><span>Post today's Day Card</span><span className={styles.circleDark}><Plus /></span></button>
    <div className={styles.nudgeCard}><Avatar>N</Avatar><div className={styles.grow}><strong>Nikhil hasn't checked in</strong><span>Missed 2 days · usually trains at 7</span></div><button className={styles.buttonDarkSmall} onClick={() => toast('Nudged Nikhil')}>Nudge</button></div>
    <article className={styles.feedCard}>
      <div className={styles.feedHead}><Avatar>R</Avatar><div className={styles.grow}><strong>Rahul</strong><span>Pull day · 7:12 AM · camera-counted</span></div><IconButton label="More options" onClick={() => toast('More options')}><MoreHorizontal /></IconButton></div>
      <button className={styles.dayCard} aria-label="Open Rahul's Day Card" onClick={() => navigate('MemberProfile')}><img className={styles.dayCardBg} src={`${A}bg_violet.jpg`} alt="" /><img className={styles.athlete} src={`${A}athlete_cutout.png`} alt="Rahul's check-in photo" /><strong>DAY<br />41</strong><span>12 pull-ups verified</span></button>
      <div className={styles.feedActions}><button onClick={() => toast('You gave Rahul a boost')}><Flame />4</button><button onClick={() => toast('Day Card saved')}><Sparkles />2</button><span className={styles.grow} /><span>Ameen: beast mode</span></div>
    </article>
    <button className={styles.battleFeed} onClick={() => navigate('Results')}><span className={styles.battleIcon}><Zap /></span><span className={styles.grow}><strong>Ameen won last night's battle</strong><small>Squats · 60s · 51 reps · you came 2nd with 47</small></span><ChevronRight /></button>
  </ScreenFrame>;
}
function CrewChat({ navigate, toast }) {
  const [draft, setDraft] = useState('');
  const [messages, setMessages] = useState([]);
  const [vote, setVote] = useState('6:30 PM');
  const send = (event) => { event.preventDefault(); const text = draft.trim(); if (!text) return; setMessages((prev) => [...prev, text]); setDraft(''); };
  return <ScreenFrame className={styles.chatScreen} footer={<form className={styles.composer} onSubmit={send}><IconButton label="Add poll, battle or photo" onClick={() => toast('Choose poll, battle or photo')}><Plus /></IconButton><label className={styles.srOnly} htmlFor="crew-message">Message</label><input id="crew-message" value={draft} onChange={(e) => setDraft(e.target.value)} placeholder="Message the crew or @buddy" /><button className={styles.sendButton} aria-label="Send" type="submit"><Send /></button></form>}>
    <Header title="Gym Bros" subtitle="5 members · Buddy is here" back={() => navigate('Crew')} right={<IconButton label="Crew members" onClick={() => navigate('Members')}><UsersRound /></IconButton>} />
    <div className={styles.chatMessages}><span className={styles.dayLabel}>Today</span>
      <div className={styles.incoming}><Avatar>A</Avatar><div><small>Ameen</small><p>Who's in tonight? Push day.</p></div></div>
      <section className={styles.pollCard}><div className={styles.pollHead}><strong>Push at 6:30 or 7?</strong><span>Poll · {vote === '6:30 PM' ? '4' : '5'} votes</span></div>{[['6:30 PM',3],['7:00 PM',1]].map(([time,count]) => <button className={`${styles.pollOption} ${vote === time ? styles.pollSelected : ''}`} key={time} onClick={() => setVote(time)}><i style={{width: vote === time ? '75%' : '25%'}} /><span>{vote === time && <Check size={16} />}{time}<b>{vote === time ? count + 1 : count}</b></span></button>)}</section>
      <div className={styles.buddyMessage}><img src={`${A}icon_chat.png`} alt="Buddy" /><div><small>Buddy</small><p>Locked 6:30. Soorya, Rahul and Ameen are in. Nikhil and Arjun haven't replied, so I'll nudge them at 5.</p></div></div>
      <button className={styles.battleInvite} onClick={() => navigate('Lobby')}><span className={styles.battleIcon}><Zap /></span><span className={styles.grow}><strong>Rahul started a battle</strong><small>Squats · 60s · 2 waiting</small></span><b>Join</b></button>
      <p className={styles.outgoing}>In. Bringing the bands.</p>
      {messages.map((message, i) => <p className={styles.outgoing} key={`${message}-${i}`}>{message}</p>)}
    </div>
  </ScreenFrame>;
}
function SessionPlan({ navigate, toast }) {
  const [time, setTime] = useState('6:30');
  return <ScreenFrame className={styles.planScreen} footer={<div className={styles.buttonRow}><button className={styles.buttonSecondary} onClick={() => toast('Nudged Nikhil and Arjun')}>Nudge maybes</button><button className={styles.buttonDark} onClick={() => { toast('Plan confirmed'); navigate('Crew'); }}>Confirm plan</button></div>}>
    <Header title="Plan tonight" subtitle="Gym Bros · Thu 10 Dec" back={() => navigate('Crew')} right={<span className={styles.headerSpacer} />} />
    <section className={styles.planHero}><div><span>Push day</span><strong>{time} <small>PM</small></strong><span><MapPin />[YOUR GYM]</span></div><div className={styles.going}><span>Going</span><div><Avatar>S</Avatar><Avatar>R</Avatar><Avatar>A</Avatar></div></div></section>
    <section className={styles.planTime}><strong>Time</strong><div>{['6:00','6:30','7:00','7:30'].map((t) => <button key={t} className={time === t ? styles.timeSelected : ''} onClick={() => setTime(t)}>{t}</button>)}</div></section>
    <section className={styles.attendanceCard}>{[['In','3 of 5',[['S','You'],['R','Rahul'],['A','Ameen']]],['Maybe','Replied 2h ago',[['N','Nikhil']]],['No reply','Buddy nudges at 5 PM',[['J','Arjun']]]].map(([label,meta,people]) => <div className={styles.attendanceGroup} key={label}><div className={styles.attendanceTitle}><strong><i className={label === 'In' ? styles.dotViolet : styles.dotGrey} />{label}</strong><span>{meta}</span></div><div className={styles.avatarStack}>{people.map(([initial,name]) => <span key={name}><Avatar>{initial}</Avatar>{name}</span>)}</div></div>)}</section>
    <div className={styles.noteCard}><MessageCircle /><span>Ameen can pick up 2 from the college gate at 6:10</span><button onClick={() => toast('Asked Ameen about the ride')}>Ask</button></div>
  </ScreenFrame>;
}
function Members({ navigate, toast, user, crew, onCrewChange, onCreateInvite, onJoinCrew }) {
  const [joinCode,setJoinCode]=useState('');const [joining,setJoining]=useState(false);const [joinMessage,setJoinMessage]=useState('');const [inviteBusy,setInviteBusy]=useState(false);
  const rows = [
    ['S','You','Admin · 23-day streak','In · 6:30'],['R','Rahul','41-day streak','Checked in 7:12 AM'],['A','Ameen','17-day streak','In · 6:30'],['N','Nikhil','Streak lost 2 days ago','Maybe'],['J','Arjun','9-day streak','No reply'],
  ];
  const inviteAction=async(mode)=>{if(!user){toast('Sign in to create or share a persistent invite. The demo crew stays available.');return;}if(!crew?.id){toast('Create a crew or join one before sharing an invite.');return;}if(crew.role!=='owner'&&crew.role!=='admin'){toast('Ask a crew owner for an invite code.');return;}setInviteBusy(true);try{const code=crew.inviteCode||await onCreateInvite(crew);if(!crew.inviteCode)onCrewChange({...crew,inviteCode:code});const text=`Join ${crew.name} on Showup with invite code ${code}`;if(mode==='share'&&navigator.share){await navigator.share({title:`Join ${crew.name}`,text});}else{await navigator.clipboard.writeText(code);toast('Invite code copied. Share it with your crew.');}}catch(error){if(error?.name!=='AbortError')toast(error?.message||'Could not create the invite code.');}finally{setInviteBusy(false);}};
  const join=async(event)=>{event.preventDefault();const code=joinCode.trim().toUpperCase();if(!/^[A-Z0-9]{4,24}$/.test(code)){setJoinMessage('Enter a valid invite code (4–24 letters or numbers).');return;}if(!user){setJoinMessage('Sign in is needed to join and save a crew. Demo screens remain available.');return;}setJoining(true);setJoinMessage('Joining crew…');try{const joined=await onJoinCrew(code);onCrewChange(joined);setJoinMessage(`Joined ${joined.name}.`);toast(`Joined ${joined.name}`);navigate('Crew');}catch(error){const message=error?.message||'That invite code could not be redeemed.';setJoinMessage(message);toast(message);}finally{setJoining(false);}};
  return <ScreenFrame tabbar activeTab="Crew" navigate={navigate}>
    <Header title="Members" subtitle={`${crew?.name||'Gym Bros'} · ${crew?'saved crew':'demo crew'}`} back={() => navigate('Crew')} right={<IconButton label="Invite member" onClick={() => inviteAction('share')}><UserRoundPlus /></IconButton>} />
    <section className={styles.inviteCard}><span className={styles.inviteIcon}><UserRoundPlus /></span><div className={styles.grow}><strong>Invite to {crew?.name||'Gym Bros'}</strong><span>{crew?.inviteCode?`Invite code ${crew.inviteCode}`:crew?.role==='member'?'Ask a crew owner for an invite code.':user?'Create a shareable code for your crew.':'Sign in to create a real invite code · demo crew'}</span><div className={styles.inlineButtons}><button disabled={inviteBusy} onClick={() => inviteAction('copy')}><Copy />{inviteBusy?'Working…':'Copy code'}</button><button disabled={inviteBusy} onClick={() => inviteAction('share')}><Share2 />Share</button></div></div></section>
    <section className={styles.dataCard}><div className={styles.sectionTitle}>Join a crew</div><form className={styles.inlineButtons} onSubmit={join}><input className={styles.textInput} aria-label="Crew invite code" autoCapitalize="characters" maxLength={24} value={joinCode} onChange={(e)=>setJoinCode(e.target.value.toUpperCase())} placeholder="Enter invite code" /><button className={styles.buttonDarkSmall} disabled={joining}>{joining?'Joining…':'Join'}</button></form><p className={styles.muted} role="status">{joinMessage||(!user?'Sign in is needed for create and join to persist; the sample crew remains navigable.':'Invite codes are case-insensitive.')}</p></section>
    <div className={styles.sectionHeading}><h2>Today</h2><span>3 checked in</span></div>
    <section className={styles.memberList}>{rows.map(([initial,name,detail,status]) => <button className={styles.memberRow} key={name} onClick={() => name === 'Rahul' && navigate('MemberProfile')}><Avatar tone={name === 'You' ? 'avatarViolet' : ''}>{initial}</Avatar><span className={styles.grow}><strong>{name}</strong><small>{detail}</small></span><span className={styles.memberStatus}><i className={status.startsWith('In') || status.startsWith('Checked') ? styles.dotViolet : styles.dotGrey} />{status}</span><ChevronRight /></button>)}</section>
    <button className={styles.createCrewLink} onClick={() => navigate('CreateCrew')}>Start another crew <ArrowRight /></button>
  </ScreenFrame>;
}
function MemberProfile({ navigate, toast }) {
  const cards = [['bg_violet.jpg','D41'],['bg_pink.jpg','D40'],['athlete_cutout.png','D39']];
  return <ScreenFrame footer={<div className={styles.buttonRow}><button className={styles.buttonSecondary} onClick={() => toast('Nudged Rahul')}>Nudge</button><button className={styles.buttonDark} onClick={() => navigate('Lobby')}><Zap />Challenge to battle</button></div>}>
    <Header title="Rahul" subtitle="Gym Bros · admin" back={() => navigate('Members')} right={<IconButton label="More options" onClick={() => toast('More options')}><MoreHorizontal /></IconButton>} />
    <section className={styles.memberHero}><Avatar tone="avatarLarge">R</Avatar><div><h1>Rahul Menon</h1><span>Bulking · trains mornings · joined Mar</span></div></section>
    <section className={styles.statsThree}>{[['41','day streak'],['96','Day Cards'],['7','battles won']].map(([n,l]) => <div key={l}><strong>{n}</strong><span>{l}</span></div>)}</section>
    <section className={styles.dataCard}><div className={styles.sectionTitle}>Head to head</div><div className={styles.headToHead}><span>You <b>2</b></span><small>5 battles</small><span>Rahul <b>3</b></span></div><div className={styles.battleDots}>{Array.from({length:5},(_,i)=><i className={i<3?styles.dotViolet:styles.dotGrey} key={i}/>)}</div><span className={styles.muted}>Last: push-ups · Rahul 38, you 35 · Tue</span></section>
    <section className={styles.dataCard}><div className={styles.sectionTitle}>Weekly split</div><div className={styles.weekStrip}>{[['M','Push'],['T','Pull'],['W','Legs'],['T','Run'],['F','Push'],['S','Pull'],['S','Rest']].map(([d,what],i)=><div key={i}><span>{d}</span><b>{what}</b></div>)}</div></section>
    <section className={styles.dataCard}><div className={styles.sectionTitle}>Recent Day Cards</div><div className={styles.recentCards}>{cards.map(([img,label])=><button key={label} onClick={() => navigate('CrewFeed')}><img src={`${A}${img}`} alt=""/><span>{label}</span></button>)}</div></section>
  </ScreenFrame>;
}
function Pact({ navigate, toast }) {
  const people = [['S','You',3],['R','Rahul',4],['A','Ameen',2],['N','Nikhil',1],['J','Arjun',2]];
  const [signed, setSigned] = useState(false);
  return <ScreenFrame footer={<button className={styles.buttonDarkFull} onClick={() => {setSigned(true); toast('You signed the crew pact');}}>{signed ? 'Pact signed' : 'Sign the pact'}</button>}>
    <Header title="Crew pact" subtitle="Week 50 · resets Sun 11:59 PM" back={() => navigate('Crew')} right={<span className={styles.headerSpacer} />} />
    <section className={styles.pactHero}><span>The rule</span><h1>4 sessions a week, each.</h1><div className={styles.pactDivider} /><div><span><small>The stake</small><strong>Losers buy the crew shakes</strong></span><img src={`${A}icon_shaker.png`} alt="3D protein shaker" /></div></section>
    <div className={styles.sectionHeading}><h2>This week</h2><span>Only camera-counted sessions count</span></div>
    <section className={styles.pactPeople}>{people.map(([initial,name,count])=><div className={styles.pactPerson} key={name}><Avatar tone={name === 'You' ? 'avatarViolet' : ''}>{initial}</Avatar><strong>{name}</strong><div className={styles.sessionDots}>{Array.from({length:4},(_,i)=><span className={i<count?styles.dotViolet:styles.dotGrey} key={i}>{i<count?<Check />:null}</span>)}</div><span>{count===4?'Done':`${4-count} to go`}</span></div>)}</section>
    <div className={styles.noteCard}><ShieldCheck /><span>Signed by Rahul, Ameen and Arjun. Needs everyone to start.</span></div>
  </ScreenFrame>;
}
const ranks = {
  Crew: [['R','Rahul','Gym Bros'],['A','Ameen','Gym Bros'],['J','Arjun','Gym Bros'],['N','Nikhil','Gym Bros']],
  Kochi: [['M','Meera K','Kaloor Lifters'],['F','Faiz','Fort Kochi Runners'],['R','Rahul','Gym Bros'],['D','Divya','Edappally Fit']],
  Friends: [['R','Rahul','Gym Bros'],['V','Vishnu','college'],['A','Ameen','Gym Bros'],['K','Kiran','college']],
};
const score = { Streak:{unit:'days',lead:[62,41],list:[41,29,17,9],me:23,place:{Crew:'2',Kochi:'38',Friends:'3'}}, Reps:{unit:'reps',lead:[2140,1610],list:[1610,1420,1205,980],me:1388,place:{Crew:'3',Kochi:'51',Friends:'2'}}, Battles:{unit:'wins',lead:[19,7],list:[7,6,4,2],me:5,place:{Crew:'3',Kochi:'44',Friends:'3'}} };
function Leaderboard({ navigate, toast }) {
  const [scope,setScope]=useState('Crew');const [metric,setMetric]=useState('Streak');
  const values=score[metric];const leaderValue=scope==='Kochi'?values.lead[0]:values.lead[1];
  const rows=ranks[scope].map(([init,name,sub],i)=>({init,name,sub,value:scope==='Kochi'?Math.round(values.list[i]*1.3):values.list[i]}));
  return <ScreenFrame tabbar activeTab="Crew" navigate={navigate}>
    <Header title="Leaderboard" subtitle="Season 1 · week 6" back={() => navigate('Crew')} right={<IconButton label="Share leaderboard" onClick={() => toast('Leaderboard ready to share')}><Share2 /></IconButton>} />
    <Segmented values={['Crew','Kochi','Friends']} value={scope} onChange={setScope} className={styles.scopeSegments} />
    <div className={styles.metricPills}>{['Streak','Reps','Battles'].map((item)=><button className={metric===item?styles.metricSelected:''} key={item} onClick={()=>setMetric(item)}>{item}</button>)}</div>
    <section className={styles.leaderCard}><img src={`${A}icon_crown.png`} alt="3D crown for first place"/><span>1st · {scope==='Kochi'?'Kochi':scope==='Friends'?'Friends':'Gym Bros'}</span><strong>{scope==='Kochi'?'Arun S · Kochi Barbell':'Rahul Menon'}</strong><b>{leaderValue}<small> {values.unit}</small></b></section>
    <section className={styles.rankList}>{rows.map((r,i)=><div className={styles.rankItem} key={r.name}><span>{i+2}</span><Avatar>{r.init}</Avatar><span className={styles.grow}><strong>{r.name}</strong><small>{r.sub}</small></span><b>{r.value}</b></div>)}</section>
    <section className={`${styles.rankItem} ${styles.youRank}`}><span>{values.place[scope]}</span><Avatar tone="avatarViolet">S</Avatar><span className={styles.grow}><strong>You</strong><small>{scope==='Kochi'?'Top 12% in Kochi':'Camera-counted only'}</small></span><b>{values.me}</b></section>
  </ScreenFrame>;
}
function CreateCrew({ navigate, toast, onCreateCrew }) {
  const [name,setName]=useState('Gym Bros');const [days,setDays]=useState([true,true,true,true,true,true,false]);const [invites,setInvites]=useState([true,false,true,false]);
  const [saving,setSaving]=useState(false);const [feedback,setFeedback]=useState('Sign in to save this crew and create a working invite code.');
  const contacts=[['V','Vishnu','+91 ••••• 21877'],['K','Kiran','+91 ••••• 44102'],['D','Devika','+91 ••••• 90015'],['M','Midhun','+91 ••••• 63320']];
  const submit=async()=>{const clean=name.trim();if(!clean||clean.length>80){setFeedback('Choose a crew name between 1 and 80 characters.');return;}setSaving(true);setFeedback('Saving your crew…');try{const result=await onCreateCrew(clean);toast(`${result.crew.name} is ready`);if(result.inviteError)toast('Crew saved, but the invite code could not be created yet. Try again from Members.');navigate('Crew');}catch(error){const message=error?.message||'Could not save this crew. Please try again.';setFeedback(message);toast(message);}finally{setSaving(false);}};
  return <ScreenFrame className={styles.formScreen} footer={<button className={styles.buttonDarkFull} disabled={saving} onClick={submit}>{saving?'Creating…':'Create crew'}</button>}>
    <Header title="Create a crew" subtitle="Up to 8 people" back={()=>navigate('Crew')} right={<span className={styles.headerSpacer}/>} />
    <div className={styles.coverArt}><img src={`${A}crew.jpg`} alt="Illustration of three friends high-fiving"/><button onClick={()=>toast('Cover photo options')}><Sparkles />Change cover</button></div>
    <label className={styles.fieldLabel} htmlFor="crew-name">Crew name</label><input className={styles.textInput} id="crew-name" maxLength={80} value={name} onChange={(e)=>setName(e.target.value)} placeholder="Name your crew" /><p className={styles.muted} role="status">{feedback}</p>
    <div className={styles.fieldLabel}>Usual training days · 6:30 PM</div><div className={styles.dayPicker}>{['M','T','W','T','F','S','S'].map((d,i)=><button aria-label={['Monday','Tuesday','Wednesday','Thursday','Friday','Saturday','Sunday'][i]} aria-pressed={days[i]} className={days[i]?styles.dayOn:''} key={i} onClick={()=>setDays((prev)=>prev.map((v,index)=>index===i?!v:v))}>{d}</button>)}</div>
    <div className={styles.sectionHeading}><h2>Invite from contacts</h2><span>{invites.filter(Boolean).length} invited</span></div><section className={styles.contactList}>{contacts.map(([initial,person,phone],i)=><div className={styles.contactRow} key={person}><Avatar>{initial}</Avatar><span className={styles.grow}><strong>{person}</strong><small>{phone}</small></span><button className={invites[i]?styles.invitedButton:styles.inviteButton} onClick={()=>setInvites((prev)=>prev.map((v,index)=>index===i?!v:v))}>{invites[i]?'Invited':'Invite'}</button></div>)}</section>
  </ScreenFrame>;
}
function Discover({ navigate, toast }) {
  const [filter,setFilter]=useState('All');
  const list=useMemo(()=>filter==='All'?activities:activities.filter((a)=>a.category===filter),[filter]);
  return <ScreenFrame tabbar activeTab="Crew" navigate={navigate}>
    <header className={styles.pageHeading}><div><span className={styles.eyebrow}>Near Thrissur · this week</span><h1>Discover</h1></div><button className={styles.hostButton} onClick={()=>navigate('HostActivity')}><Plus />Host</button></header>
    <div className={styles.filterRow}>{['All','Runs','Combat','Turf'].map((f)=><button className={filter===f?styles.filterActive:''} key={f} onClick={()=>setFilter(f)}>{f}</button>)}</div>
    <section className={styles.featuredActivity}><div className={styles.featuredImage}><img src={`${A}hero.jpg`} alt="Runner artwork"/><span>Featured</span></div><div className={styles.ticketLine}><i/><i/></div><div className={styles.featuredCopy}><h2>Sunday 5K, Vadakkunnathan loop</h2><span>Sun 14 Dec · 6:00 AM · 1.2 km away</span><div className={styles.activityProgress}><div><span>18 of 25 going</span><span>7 spots left</span><i><b /></i></div><button onClick={()=>navigate('ActivityDetail')}>Join</button></div></div></section>
    <div className={styles.sectionHeading}><h2>This week</h2><span>{list.length} {list.length===1?'activity':'activities'}</span></div><section className={styles.activityList}>{list.map((a)=><div className={styles.activityRow} key={a.name}><div className={styles.dateTile}><span>{a.dow}</span><strong>{a.day}</strong></div><div className={styles.grow}><strong>{a.name}</strong><span><i style={{background:a.dot}}/>{a.meta}</span></div><button onClick={()=>navigate('ActivityDetail')}>Join</button></div>)}</section>
  </ScreenFrame>;
}
function ActivityDetail({ navigate, toast }) {
  return <ScreenFrame className={styles.detailScreen} footer={<div className={styles.buttonRow}><button className={styles.buttonSecondary} onClick={()=>toast('Message sent to Fort Kochi Runners')}>Ask host</button><button className={styles.buttonDark} onClick={()=>toast('Request to join sent')}><UserRoundPlus />Request to join</button></div>}>
    <Header title="Activity" subtitle="Discover · Kochi" back={()=>navigate('Discover')} right={<IconButton label="Share activity" onClick={()=>toast('Activity ready to share')}><Share2 /></IconButton>} />
    <div className={styles.activityHeroImage}><img src={`${A}hero.jpg`} alt="Illustration of a runner"/><span><Zap />Run · 5K · all paces</span></div>
    <div className={styles.activityTitle}><h1>Sunday 5K at Marine Drive</h1><div><Avatar>F</Avatar><span>Hosted by <b>Fort Kochi Runners</b> · 14 runs hosted</span></div></div>
    <section className={styles.detailGrid}>{[['When','Sun 14 Dec · 6:00 AM'],['Entry','Free'],['Spots','12 of 20 filled'],['Meet at','[MEETING POINT]']].map(([label,value])=><div key={label}><span>{label}</span><strong>{value}</strong>{label==='Spots'&&<i><b/></i>}</div>)}</section>
    <div className={styles.goingRow}><div className={styles.overlapAvatars}>{['R','M','F','D','+8'].map((x,i)=><Avatar key={i}>{x}</Avatar>)}</div><span>Rahul + 11 going</span><button onClick={()=>navigate('MemberProfile')}>See all</button></div>
    <div className={styles.mapCard}><svg viewBox="0 0 350 92" preserveAspectRatio="none" aria-hidden="true"><path d="M0 70 C60 60 90 30 150 34 S260 70 350 40"/><path d="M40 0 L70 92 M210 0 L240 92"/><path d="M60 64 C110 48 140 36 190 40 S260 56 300 46"/></svg><span><MapPin />Map · [MEETING POINT]</span></div>
  </ScreenFrame>;
}
function HostActivity({ navigate, toast }) {
  const [type,setType]=useState('Run');const [spots,setSpots]=useState(20);const [paid,setPaid]=useState(false);const [visibility,setVisibility]=useState('Public');
  const [title,setTitle]=useState('Sunday 5K at Marine Drive');const [date,setDate]=useState('Sun 14 Dec');const [time,setTime]=useState('6:00 AM');const [location,setLocation]=useState('');const [fee,setFee]=useState('₹ 149');
  const input=(label,value,setValue,placeholder='',icon=null)=> <label className={styles.fieldGroup}><span>{label}</span><div className={styles.inputWrap}>{icon}{<input aria-label={label} value={value} onChange={(e)=>setValue(e.target.value)} placeholder={placeholder}/>}</div></label>;
  return <ScreenFrame className={styles.formScreen} footer={<button className={styles.buttonDarkFull} onClick={()=>{toast('Activity published');navigate('ActivityDetail');}}>Publish activity</button>}>
    <Header title="Host an activity" subtitle="Public or crew only" back={()=>navigate('Discover')} right={<span className={styles.headerSpacer}/>} />
    <label className={styles.fieldGroup}><span>Type</span><div className={styles.typePicker}>{['Run','Gym session','Football','Open mat','Yoga'].map((v)=><button className={type===v?styles.typeSelected:''} key={v} onClick={()=>setType(v)}>{v}</button>)}</div></label>
    {input('Title',title,setTitle,'Sunday 5K at Marine Drive')}
    <div className={styles.twoFields}>{input('Date',date,setDate,'Sun 14 Dec',<CalendarDays/>)}{input('Time',time,setTime,'6:00 AM',<Clock3/>)}</div>
    {input('Location',location,setLocation,'Add a meeting point',<MapPin/>)}
    <div className={styles.twoFields}><div className={styles.fieldGroup}><span>Spots</span><div className={styles.stepper}><button aria-label="Fewer spots" onClick={()=>setSpots((n)=>Math.max(2,n-1))}>−</button><strong>{spots}</strong><button aria-label="More spots" onClick={()=>setSpots((n)=>n+1)}>+</button></div></div><div className={styles.fieldGroup}><span>Entry</span><Segmented values={['Free','Paid']} value={paid?'Paid':'Free'} onChange={(v)=>setPaid(v==='Paid')}/></div></div>
    {paid&&<label className={styles.fieldGroup}><span>Fee per person</span><input className={styles.textInput} value={fee} onChange={(e)=>setFee(e.target.value)}/><small>Showup keeps 8% of paid entries. You get paid out every Monday.</small></label>}
    <div className={styles.fieldGroup}><span>Who can join</span><Segmented values={['Crew only','Public']} value={visibility} onChange={setVisibility}/></div>
  </ScreenFrame>;
}
function Profile({ navigate, toast, user }) {
  const rows=[['Streak history','23 days','History'],['Day Cards','24 cards','Gallery'],['What Buddy knows','Coach tone','BuddyMemory']];
  return <ScreenFrame tabbar activeTab="Profile" navigate={navigate}>
    <header className={styles.profileHead}><Avatar tone="avatarProfile">{(user?.displayName || user?.email || 'S').slice(0,1).toUpperCase()}</Avatar><div className={styles.grow}><h1>{user?.displayName || 'Soorya'}</h1><span>{user?.email || 'Cutting to 72 kg · Gym Bros'}</span></div><IconButton label="Settings" onClick={()=>navigate('Settings')}><Settings2/></IconButton></header>
    <section className={styles.statsThree}>{[['23','Day streak'],['61','Day Cards'],['18','Protein days']].map(([n,label])=><div key={label}><strong>{n}</strong><span>{label}</span></div>)}</section>
    <section className={styles.weekCard}><div className={styles.sectionHeading}><h2>Weekly split</h2><button className={styles.textAction} onClick={()=>toast('Edit weekly split')}>Edit</button></div><div className={styles.weekStrip}>{week.map((d)=> <div key={d.dow}><span>{d.dow}</span><b className={styles[d.tone]}>{d.what}</b></div>)}</div></section>
    <section className={styles.proCard}><img src={`${A}icon_chest.png`} alt="3D reward chest"/><strong>Showup Pro</strong><span>Reels, every card style, unlimited crews</span><div><b>₹149<small> / month</small></b><button onClick={()=>navigate('Paywall')}>Try 7 days free</button></div></section>
    <section className={styles.profileRows}>{rows.map(([label,value,id])=><button key={id} onClick={()=>navigate(id)}><span>{label}</span><span>{value}<ChevronRight/></span></button>)}</section>
  </ScreenFrame>;
}
function Paywall({ navigate, toast }) {
  const [plan,setPlan]=useState('year');
  const features=[['Every Day Card style','Poster, Sprint, Night and new drops monthly'],['Progress reels','Your Day Cards stitched into a shareable reel'],['Rep Royale ranked','Ranked battles and custom crew challenges'],['Buddy memory','Remembers your lifts, meals and crew']];
  return <ScreenFrame className={styles.paywallScreen} footer={<div className={styles.paywallFooter}><button onClick={()=>toast(`Your 7-day ${plan==='year'?'yearly':'monthly'} trial is ready`)}>Start 7-day free trial</button><p>Then {plan==='year'?'₹999 per year':'₹149 per month'}. Cancel anytime in Settings.</p></div>}>
    <div className={styles.paywallTop}><IconButton label="Close" dark onClick={()=>navigate('Profile')}><X/></IconButton><button onClick={()=>toast('Purchases restored')}>Restore</button></div>
    <div className={styles.proHeading}><div><span>Showup Pro</span><h1>Show up harder.</h1></div><img src={`${A}icon_chest.png`} alt="3D reward chest"/></div>
    <section className={styles.proFeatures}>{features.map(([title,sub])=><div key={title}><span><Check/></span><p><strong>{title}</strong><small>{sub}</small></p></div>)}</section>
    <section className={styles.planOptions}>{[['year','Yearly','₹83 / month, billed yearly','₹999'],['month','Monthly','Billed every month','₹149']].map(([id,name,note,price])=><button className={plan===id?styles.planSelected:''} key={id} onClick={()=>setPlan(id)}><i className={plan===id?styles.radioOn:''}/><span><strong>{name}</strong><small>{note}</small></span>{id==='year'&&<b className={styles.saveBadge}>Save 44%</b>}<strong className={styles.planPrice}>{price}</strong></button>)}</section>
  </ScreenFrame>;
}
function Settings({ navigate, toast, user, onSignOut }) {
  const [toggles,setToggles]=useState([true,true,true]);
  const change=(index)=>setToggles((prev)=>prev.map((v,i)=>i===index?!v:v));
  const row=(label,value,action)=> <button className={styles.settingsRow} key={label} onClick={action}><span>{label}</span><span>{value&&<small>{value}</small>}<ChevronRight/></span></button>;
  return <ScreenFrame className={styles.settingsScreen} footer={<button className={styles.signOut} onClick={()=>onSignOut ? onSignOut() : navigate('SignIn')}>{user ? 'Sign out' : 'Sign in'}</button>}>
    <Header title="Settings" back={()=>navigate('Profile')} right={<span className={styles.headerSpacer}/>} />
    <section className={styles.accountCard}><Avatar tone="avatarViolet">{(user?.displayName || user?.email || 'S').slice(0,1).toUpperCase()}</Avatar><span className={styles.grow}><strong>{user?.displayName || 'Soorya'}</strong><small>{user?.email || 'Demo profile · sign in to sync'}</small></span><b>PRO</b></section>
    <section className={styles.settingsGroup}><h2>Notifications</h2>{['Crew check-ins','Battle invites','Buddy nudges'].map((label,i)=><div className={styles.toggleRow} key={label}><span>{label}</span><button role="switch" aria-checked={toggles[i]} aria-label={label} className={`${styles.toggle} ${toggles[i]?styles.toggleOn:''}`} onClick={()=>change(i)}><i/></button></div>)}</section>
    <section className={styles.settingsGroup}><h2>Camera and privacy</h2>{row('Rep counting','On device',()=>toast('Rep counting happens on device'))}{row('Video','Never uploaded',()=>toast('Workout video is never uploaded'))}{row('Day Card photos','Crew only',()=>toast('Photo visibility: Crew only'))}</section>
    <section className={styles.settingsGroup}><h2>Preferences</h2>{row('Units','kg · km',()=>toast('Units: kg · km'))}{row('Buddy memory','',()=>navigate('BuddyMemory'))}{row('Showup Pro','Active',()=>navigate('Paywall'))}</section>
  </ScreenFrame>;
}

const routes={crew:Crew,crewfeed:CrewFeed,crewchat:CrewChat,sessionplan:SessionPlan,members:Members,memberprofile:MemberProfile,pact:Pact,leaderboard:Leaderboard,createcrew:CreateCrew,discover:Discover,activitydetail:ActivityDetail,hostactivity:HostActivity,profile:Profile,paywall:Paywall,settings:Settings};
/** Route IDs are the exact design names, e.g. "Crew", "MemberProfile", "Paywall". */
export function SocialProfileScreen({ screen, navigate = () => {}, toast = () => {}, user = null, onSignOut = null }) {
  const key=String(screen||'Crew').replace(/\.dc\.html$/i,'').replace(/[^a-z]/gi,'').toLowerCase();
  const View=routes[key]||Crew;
  const [crew,setCrew]=useState(null);

  useEffect(()=>{
    if(key!=='members')return undefined;
    let active=true;
    if(!user?.id){setCrew(null);return ()=>{active=false;};}
    const supabase=createSupabaseBrowserClient();
    if(!supabase)return undefined;
    fetchMyCrew(supabase,user.id).then((value)=>{if(active&&value)setCrew(value);}).catch((error)=>{if(active)toast(error?.message||'Could not load your saved crew.');});
    return ()=>{active=false;};
  },[key,user?.id,toast]);

  const createPersistedCrew=async(name)=>{
    const {supabase,user:currentUser}=await getSignedInClient();
    const {data:created,error}=await supabase.from('crews').insert({owner_id:currentUser.id,name,slug:crewSlug(name)})
      .select('id,name,slug').single();
    if(error)throw error;
    const saved={...created,role:'owner',inviteCode:null};setCrew(saved);
    try{const inviteCode=await createCrewInvite(supabase,created.id,currentUser.id);const withInvite={...saved,inviteCode};setCrew(withInvite);return {crew:withInvite,inviteError:null};}
    catch(inviteError){return {crew:saved,inviteError};}
  };
  const createPersistentInvite=async(targetCrew)=>{
    const {supabase,user:currentUser}=await getSignedInClient();
    const code=await createCrewInvite(supabase,targetCrew.id,currentUser.id);
    setCrew({...targetCrew,inviteCode:code});return code;
  };
  const joinPersistentCrew=async(code)=>{
    const {supabase}=await getSignedInClient();
    const {data:crewId,error}=await supabase.rpc('join_crew',{p_invite_code:code});
    if(error)throw error;
    if(typeof crewId!=='string'||!crewId)throw new Error('Crew joined, but its details could not be loaded.');
    const {data:joined,error:loadError}=await supabase.from('crews').select('id,name,slug').eq('id',crewId).single();
    if(loadError)throw loadError;
    const saved={...joined,role:'member',inviteCode:null};setCrew(saved);return saved;
  };
  return <div className={styles.root}><View navigate={navigate} toast={toast} user={user} onSignOut={onSignOut} crew={crew} onCrewChange={setCrew} onCreateCrew={createPersistedCrew} onCreateInvite={createPersistentInvite} onJoinCrew={joinPersistentCrew}/></div>;
}

