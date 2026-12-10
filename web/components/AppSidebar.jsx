'use client';

import { useEffect, useState } from 'react';
import { usePathname } from 'next/navigation';
import {
  Bot, CalendarRange, Compass, House, ImageIcon, Plus, Settings2, UserRound, UsersRound, Utensils, Zap,
} from 'lucide-react';
import { createSupabaseBrowserClient } from '../lib/supabase/client';
import { dicebear } from '../lib/avatar';

// Desktop-only navigation. Phones keep each screen's own floating tab bar.
const NAV = [
  { label: 'Today', href: '/#Main', icon: House, match: ['Main', 'Notifications'] },
  { label: 'Rep Royale', href: '/battle', icon: Zap, path: '/battle' },
  { label: 'Crew', href: '/#Crew', icon: UsersRound, match: ['Crew', 'CrewFeed', 'CrewChat', 'SessionPlan', 'Members', 'MemberProfile', 'Pact', 'Leaderboard', 'CreateCrew'] },
  { label: 'Discover', href: '/#Discover', icon: Compass, match: ['Discover', 'ActivityDetail', 'HostActivity'] },
  { label: 'Journey', href: '/journey', icon: ImageIcon, path: '/journey' },
  { label: 'Meals', href: '/meals', icon: Utensils, path: '/meals', match: ['MealCapture', 'Meal', 'Nutrition'] },
  { label: 'Buddy (AI coach)', href: '/#Buddy', icon: Bot, match: ['Buddy', 'BuddyMemory', 'SlipRadar'] },
  { label: 'Day Card', href: '/daycard', icon: CalendarRange, path: '/daycard' },
];
const HIDDEN_ON = ['Onboarding', 'SignIn', 'Setup', 'Calibrate', 'JoinCrew'];

function useHash() {
  const [hash, setHash] = useState('');
  useEffect(() => {
    const read = () => setHash(decodeURIComponent(window.location.hash.replace(/^#/, '')));
    read();
    window.addEventListener('hashchange', read);
    window.addEventListener('showup:route', read);
    return () => { window.removeEventListener('hashchange', read); window.removeEventListener('showup:route', read); };
  }, []);
  return hash;
}

export default function AppSidebar() {
  const pathname = usePathname() || '/';
  const hash = useHash();
  const [me, setMe] = useState(null);
  useEffect(() => {
    const supabase = createSupabaseBrowserClient();
    if (!supabase) return undefined;
    const load = async (user) => {
      if (!user) { setMe(null); return; }
      const { data } = await supabase.from('profiles').select('display_name,avatar_url').eq('id', user.id).maybeSingle();
      setMe({ name: data?.display_name || user.email, avatar: data?.avatar_url || dicebear(user.id), email: user.email });
    };
    supabase.auth.getUser().then(({ data }) => load(data?.user)).catch(() => {});
    const { data: { subscription } } = supabase.auth.onAuthStateChange((_e, session) => { load(session?.user); });
    return () => subscription.unsubscribe();
  }, []);

  if (pathname === '/' && HIDDEN_ON.includes(hash)) return null;
  if (/^\/battle\/[^/]+\/(live|countdown|screen)/.test(pathname) || pathname.startsWith('/join/')) return null;
  const phoneTabs = pathname !== '/' && <nav className="route-tabbar" aria-label="Main navigation">
    {[['Today', '/#Main', House], ['Royale', '/battle', Zap], ['Check in', '/#Camera', Plus], ['Crew', '/#Crew', UsersRound], ['Profile', '/#Profile', UserRound]].map(([label, href, Icon]) => {
      const on = label === 'Royale' ? pathname.startsWith('/battle') : false;
      return <a key={label} href={href} aria-label={label} className={`${label === 'Check in' ? 'check' : ''}${on ? ' active' : ''}`}><Icon size={20} strokeWidth={1.8} /></a>;
    })}
  </nav>;

  const isActive = (item) => (item.path ? pathname.startsWith(item.path) : pathname === '/' && (item.match || []).includes(hash || 'Main'));
  const go = (event, href) => {
    // Same-page hash routes: let the SPA switch screens without a reload.
    if (pathname === '/' && href.startsWith('/#')) { event.preventDefault(); window.location.hash = href.slice(2); }
  };

  return <><aside className="app-sidebar" aria-label="Showup">
    <a className="sidebar-brand" href="/#Main" onClick={(e) => go(e, '/#Main')}><img className="sidebar-logo" src="/brand/showup-mark.png" alt="" width="32" height="32" /><span>showup</span></a>
    <a className="sidebar-checkin" href="/#Camera" onClick={(e) => go(e, '/#Camera')}><Plus size={18} strokeWidth={2.2} />Check in</a>
    <nav className="sidebar-nav" aria-label="Sections">
      {NAV.map((item) => { const Icon = item.icon; const active = isActive(item); return <a key={item.label} href={item.href} onClick={(e) => go(e, item.href)} className={active ? 'active' : ''} aria-current={active ? 'page' : undefined}><Icon size={19} strokeWidth={1.8} /><span>{item.label}</span></a>; })}
    </nav>
    <div className="sidebar-foot">
      {me
        ? <a className="sidebar-me" href="/#Profile" onClick={(e) => go(e, '/#Profile')}><span className="sidebar-avatar" style={me.avatar ? { backgroundImage: `url(${me.avatar})` } : undefined}>{me.avatar ? '' : (me.name || 'S')[0].toUpperCase()}</span><span className="sidebar-me-copy"><b>{me.name}</b><small>{me.email}</small></span><UserRound size={16} /></a>
        : <a className="sidebar-me" href="/#SignIn" onClick={(e) => go(e, '/#SignIn')}><span className="sidebar-avatar">?</span><span className="sidebar-me-copy"><b>Sign in</b><small>or try the demo</small></span></a>}
      <a className="sidebar-settings" href="/#Settings" onClick={(e) => go(e, '/#Settings')}><Settings2 size={16} />Settings</a>
    </div>
  </aside>{phoneTabs}</>;
}
