'use client';

import { useCallback, useEffect, useRef, useState } from 'react';
import styles from './landing.module.css';

const START = '/#Onboarding';
const SIGN_IN = '/#SignIn';
const LINKS = [
  { href: '#how', label: 'How it works' },
  { href: '#features', label: 'Features' },
  { href: '#apps', label: 'iPhone & web' },
];

function prefersReducedMotion() {
  return typeof window !== 'undefined' && window.matchMedia?.('(prefers-reduced-motion: reduce)').matches;
}

/** Types `text` once, starting when `start` turns true. Returns the visible part and whether it finished. */
function useTyping(text, start, { delay = 0, speed = 60 } = {}) {
  const [count, setCount] = useState(0);
  useEffect(() => {
    if (!start) return undefined;
    if (prefersReducedMotion()) { setCount(text.length); return undefined; }
    let i = 0;
    let timer = window.setTimeout(function tick() {
      i += 1;
      setCount(i);
      if (i < text.length) timer = window.setTimeout(tick, speed);
    }, delay);
    return () => window.clearTimeout(timer);
  }, [start, text, delay, speed]);
  return [text.slice(0, count), count >= text.length];
}

function useInView(options) {
  const ref = useRef(null);
  const [inView, setInView] = useState(false);
  useEffect(() => {
    const node = ref.current;
    if (!node) return undefined;
    if (!('IntersectionObserver' in window)) { setInView(true); return undefined; }
    const observer = new IntersectionObserver(([entry]) => {
      if (entry.isIntersecting) { setInView(true); observer.disconnect(); }
    }, options);
    observer.observe(node);
    return () => observer.disconnect();
  }, []); // eslint-disable-line react-hooks/exhaustive-deps
  return [ref, inView];
}

function Logo({ small = false }) {
  return (
    <a href="/" className={`${styles.logo} ${small ? styles.logoSmall : ''}`} aria-label="Showup home">
      <img src="/brand/showup-mark.png" alt="" width={32} height={32} />
      <span>showup</span>
    </a>
  );
}

function PhoneGlyph() {
  return (
    <svg width="16" height="18" viewBox="0 0 16 18" aria-hidden="true" className={styles.glyph}>
      <rect x="3" y="1" width="10" height="16" rx="2.6" fill="none" stroke="currentColor" strokeWidth="1.6" />
      <path d="M6.6 3.6h2.8" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" />
    </svg>
  );
}

function Phone({ src, alt, priority = false, className = '' }) {
  return (
    <div className={`${styles.phone} ${className}`}>
      <img src={src} alt={alt} width={780} height={1688} loading={priority ? 'eager' : 'lazy'} decoding="async" />
    </div>
  );
}

function PlayGlyph() {
  return (
    <svg width="14" height="14" viewBox="0 0 14 14" aria-hidden="true" className={styles.glyph}>
      <path d="M4 2.6v8.8a.6.6 0 0 0 .9.5l7-4.4a.6.6 0 0 0 0-1L4.9 2.1a.6.6 0 0 0-.9.5Z" fill="currentColor" />
    </svg>
  );
}

function DemoModal({ onClose }) {
  const dialog = useRef(null);
  const closeButton = useRef(null);
  useEffect(() => {
    const opener = document.activeElement;
    const { overflow } = document.body.style;
    document.body.style.overflow = 'hidden';
    closeButton.current?.focus();
    const onKey = (event) => {
      if (event.key === 'Escape') { event.preventDefault(); onClose(); return; }
      if (event.key !== 'Tab' || !dialog.current) return;
      const focusable = [...dialog.current.querySelectorAll('button, video, a[href]')];
      const first = focusable[0];
      const last = focusable[focusable.length - 1];
      if (event.shiftKey && document.activeElement === first) { event.preventDefault(); last.focus(); }
      else if (!event.shiftKey && document.activeElement === last) { event.preventDefault(); first.focus(); }
    };
    document.addEventListener('keydown', onKey);
    return () => {
      document.removeEventListener('keydown', onKey);
      document.body.style.overflow = overflow;
      dialog.current?.querySelector('video')?.pause();
      if (opener && typeof opener.focus === 'function') opener.focus();
    };
  }, [onClose]);

  return (
    <div className={styles.modalBackdrop} onMouseDown={(event) => { if (event.target === event.currentTarget) onClose(); }}>
      <div ref={dialog} className={styles.modal} role="dialog" aria-modal="true" aria-labelledby="demo-title">
        <div className={styles.modalBar}>
          <h2 id="demo-title">Showup in 90 seconds</h2>
          <button ref={closeButton} type="button" className={styles.modalClose} onClick={onClose} aria-label="Close video">
            <svg width="14" height="14" viewBox="0 0 14 14" aria-hidden="true"><path d="M2 2l10 10M12 2 2 12" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" /></svg>
          </button>
        </div>
        <video className={styles.modalVideo} src="/demo.mp4" poster="/landing/showup-demo-poster.jpg" controls playsInline preload="none" autoPlay>
          Your browser can’t play this video. <a href="/demo.mp4">Download the demo</a>.
        </video>
      </div>
    </div>
  );
}

function useDemo() {
  const [open, setOpen] = useState(false);
  const close = useCallback(() => setOpen(false), []);
  const modal = open ? <DemoModal onClose={close} /> : null;
  return [() => setOpen(true), modal];
}

function Header() {
  const [scrolled, setScrolled] = useState(false);
  const [open, setOpen] = useState(false);
  const toggle = useRef(null);
  const panel = useRef(null);

  useEffect(() => {
    const onScroll = () => setScrolled(window.scrollY > 8);
    onScroll();
    window.addEventListener('scroll', onScroll, { passive: true });
    return () => window.removeEventListener('scroll', onScroll);
  }, []);

  const close = useCallback((returnFocus = true) => {
    setOpen(false);
    if (returnFocus) toggle.current?.focus();
  }, []);

  useEffect(() => {
    if (!open) return undefined;
    panel.current?.querySelector('a')?.focus();
    const onKey = (event) => { if (event.key === 'Escape') close(); };
    const onResize = () => { if (window.innerWidth > 860) close(false); };
    document.addEventListener('keydown', onKey);
    window.addEventListener('resize', onResize);
    return () => { document.removeEventListener('keydown', onKey); window.removeEventListener('resize', onResize); };
  }, [open, close]);

  return (
    <header className={`${styles.header} ${scrolled || open ? styles.headerScrolled : ''}`}>
      <div className={styles.headerInner}>
        <Logo />
        <nav className={styles.headerLinks} aria-label="Sections">
          {LINKS.map((link) => <a key={link.href} href={link.href}>{link.label}</a>)}
        </nav>
        <div className={styles.headerActions}>
          <a href={SIGN_IN} className={styles.signIn}>Sign in</a>
          <a href={START} className={styles.pillSmall}>Get started</a>
          <button
            ref={toggle}
            type="button"
            className={styles.menuButton}
            aria-expanded={open}
            aria-controls="landing-menu"
            aria-label={open ? 'Close menu' : 'Open menu'}
            onClick={() => (open ? close() : setOpen(true))}
          >
            <span className={open ? styles.menuIconOpen : styles.menuIcon} aria-hidden="true"><i /><i /></span>
          </button>
        </div>
      </div>
      <div id="landing-menu" ref={panel} className={styles.menuPanel} hidden={!open}>
        {LINKS.map((link) => <a key={link.href} href={link.href} onClick={() => close(false)}>{link.label}</a>)}
        <a href={SIGN_IN} onClick={() => close(false)}>Sign in</a>
        <a href={START} className={styles.pill} onClick={() => close(false)}>Start free</a>
      </div>
    </header>
  );
}

function Hero() {
  const [openDemo, demoModal] = useDemo();
  const [ready, setReady] = useState(false);
  useEffect(() => { setReady(true); }, []);
  const [typed, done] = useTyping('showing up.', ready, { delay: 700, speed: 75 });

  return (
    <section className={styles.hero} aria-labelledby="hero-title">
      <div className={styles.heroCopy}>
        <h1 id="hero-title" className={styles.heroTitle} aria-label="You don't quit the gym. You just stop showing up.">
          <span aria-hidden="true">You don’t quit the gym. You just stop </span>
          <span className={styles.typeSlot} aria-hidden="true">
            <span className={styles.typeGhost}>showing up.</span>
            <span className={styles.typeLive}>
              <span className={styles.gradientText}>{typed}</span>
              <span className={`${styles.caret} ${done ? styles.caretDone : ''}`} />
            </span>
          </span>
        </h1>
        <p className={styles.heroLead}>
          Showup keeps a streak your friends can see. One photo a day, a crew that notices, and a nudge before you slip.
        </p>
        <div className={styles.ctaRow}>
          <a href={START} className={styles.pill}>Start free</a>
          <a href="#apps" className={styles.pillOutline}><PhoneGlyph />Download for iPhone</a>
          <button type="button" className={styles.textButton} onClick={openDemo}><span className={styles.playDot}><PlayGlyph /></span>Watch the demo</button>
        </div>
        {demoModal}
        <p className={styles.heroNote}>Free on the web today. The iPhone app is on its way to the App Store.</p>
      </div>
      <div className={styles.heroVisual}>
        <Phone src="/landing/screen-today.jpg" alt="Showup Today screen with a 23-day streak and a slide to check in button" priority className={styles.heroPhone} />
      </div>
    </section>
  );
}

function Statement() {
  const [ref, inView] = useInView({ threshold: 0.6 });
  const [typed, done] = useTyping('showup', inView, { delay: 250, speed: 110 });
  return (
    <section className={styles.statement} aria-label="What Showup does">
      <p ref={ref} className={styles.statementText}>
        Most fitness apps track what you did.{' '}
        <span className={styles.gradientPill} aria-label="Showup">
          <span aria-hidden="true">{typed}</span>
          <span className={`${styles.pillCaret} ${done ? styles.caretDone : ''}`} aria-hidden="true" />
        </span>{' '}
        makes sure someone notices when you don’t.
      </p>
    </section>
  );
}

const STEPS = [
  {
    title: 'Check in with a photo',
    body: 'Slide, snap, done. Ten seconds after your workout and the streak moves forward.',
    src: '/landing/step-checkin.jpg',
    alt: 'Streak card showing 23 days and the slide to check in control',
  },
  {
    title: 'Clear today’s checklist',
    body: 'Check in, log a meal, hit your protein, move. Each one earns points toward your next level.',
    src: '/landing/step-checklist.jpg',
    alt: 'Daily checklist with points, level and four tasks',
  },
  {
    title: 'Your crew sees it',
    body: 'Everyone in your crew sees who’s in tonight. Skip, and they can nudge you.',
    src: '/landing/step-crew.jpg',
    alt: 'Crew screen showing who is in for leg day tonight',
  },
];

function HowItWorks() {
  return (
    <section id="how" className={styles.section} aria-labelledby="how-title">
      <div className={styles.sectionHead}>
        <h2 id="how-title" className={styles.h2}>Three things, every day.</h2>
        <p className={styles.lead}>The whole app is built around one habit: turning up and letting someone see it.</p>
      </div>
      <ol className={styles.steps}>
        {STEPS.map((step, index) => (
          <li key={step.title} className={styles.step}>
            <div className={styles.stepShot}><img src={step.src} alt={step.alt} width={780} height={540} loading="lazy" decoding="async" /></div>
            <span className={styles.stepNumber} aria-hidden="true">{index + 1}</span>
            <h3>{step.title}</h3>
            <p>{step.body}</p>
          </li>
        ))}
      </ol>
    </section>
  );
}

const MEAL = [
  { name: 'Grilled chicken breast', meta: '150 g · 310 kcal', protein: 52 },
  { name: 'Cooked rice', meta: '1 cup · 205 kcal', protein: 4 },
  { name: 'Boiled egg', meta: '1 large · 80 kcal', protein: 6 },
  { name: 'Broccoli and salad', meta: '1 cup · 85 kcal', protein: 6 },
];

const BOARD = [
  { name: 'You', reps: 60 },
  { name: 'Rahul', reps: 55 },
  { name: 'Ameen', reps: 40 },
];

function Features() {
  return (
    <section id="features" className={styles.section} aria-labelledby="features-title">
      <div className={styles.sectionHead}>
        <h2 id="features-title" className={styles.h2}>And when you want more.</h2>
        <p className={styles.lead}>Extras that make the daily habit something you look forward to.</p>
      </div>

      <div className={styles.featureGrid}>
        <article className={`${styles.feature} ${styles.featureRoyale}`}>
          <div className={styles.featureCopy}>
            <h3>Rep Royale</h3>
            <p>Battle your crew for 60 seconds. The phone camera counts every squat, push-up and jumping jack, so nobody can fudge it.</p>
          </div>
          <figure className={styles.board} aria-label="Example battle result: You 60 squats, Rahul 55, Ameen 40">
            <figcaption>60 seconds of squats, counted by the camera</figcaption>
            <div className={styles.boardCols}>
              {BOARD.map((row, index) => (
                <div key={row.name} className={styles.boardCol}>
                  <span className={styles.boardTrack}>
                    <span className={styles.boardReps} style={{ bottom: `calc(${Math.round((row.reps / 60) * 70)}% + 12px)` }}>{row.reps}</span>
                    <span className={`${styles.boardBar} ${index === 0 ? styles.boardBarWin : ''}`} style={{ height: `${Math.round((row.reps / 60) * 70)}%` }} />
                  </span>
                  <span className={styles.boardName}>{row.name}</span>
                </div>
              ))}
            </div>
          </figure>
        </article>

        <article className={`${styles.feature} ${styles.featureMeal}`}>
          <div className={styles.featureCopy}>
            <h3>Meals from a photo</h3>
            <p>Snap your plate. Buddy names each item and counts protein and calories. Tap any number to fix it.</p>
          </div>
          <div className={styles.meal} aria-label="Example meal estimate">
            <div className={styles.mealTotal}><b>680</b> kcal <span>·</span> <b>68 g</b> protein</div>
            <ul>
              {MEAL.map((item) => (
                <li key={item.name}>
                  <span className={styles.mealName}>{item.name}<small>{item.meta}</small></span>
                  <span className={styles.mealProtein}>{item.protein} g <small>protein</small></span>
                </li>
              ))}
            </ul>
          </div>
        </article>

        <article className={`${styles.feature} ${styles.featureBuddy}`}>
          <div className={styles.featureCopy}>
            <h3>Buddy, your AI coach</h3>
            <p>It knows your check-ins, meals and plan, so the advice fits your week.</p>
          </div>
          <div className={styles.chat} aria-label="Example chat with Buddy">
            <p className={styles.chatMe}>Had chicken, rice and eggs. What should I eat tonight?</p>
            <p className={styles.chatBot}>You’re at 63 of 130 g protein. Paneer or curd with dinner gets you most of the way.</p>
          </div>
        </article>

        <article className={`${styles.feature} ${styles.featureMap}`}>
          <div className={styles.featureCopy}>
            <h3>Things to join nearby</h3>
            <p>Runs, open gyms and crew sessions on a map. Tap Join and your crew sees you’re going.</p>
          </div>
          <div className={styles.shot}><img src="/landing/screen-discover.jpg" alt="Map of Thrissur with pins for nearby fitness events" width={696} height={523} loading="lazy" decoding="async" /></div>
        </article>

        <article className={`${styles.feature} ${styles.featureReel}`}>
          <div className={styles.featureCopy}>
            <h3>Your transformation reel</h3>
            <p>Every check-in photo, cut to the beat with music. Ready to post.</p>
          </div>
          <div className={styles.reelShot}><img src="/landing/screen-reel.jpg" alt="Transformation reel comparing day 1 and day 29 with a 23-day streak" width={646} height={1148} loading="lazy" decoding="async" /></div>
        </article>
      </div>
    </section>
  );
}

function Apps() {
  const [note, setNote] = useState('');
  return (
    <section id="apps" className={styles.section} aria-labelledby="apps-title">
      <div className={styles.sectionHead}>
        <h2 id="apps-title" className={styles.h2}>Same streak on iPhone and the web.</h2>
        <p className={styles.lead}>Check in from your phone at the gym, plan your week on a laptop. Everything stays in sync.</p>
      </div>
      <div className={styles.devices}>
        <div className={styles.browser}>
          <div className={styles.browserBar} aria-hidden="true">
            <span className={styles.dots}><i /><i /><i /></span>
            <span className={styles.url}>showup.zevora.io</span>
          </div>
          <img src="/landing/screen-desktop.jpg" alt="Showup web app Today page on a desktop browser" width={1600} height={1002} loading="lazy" decoding="async" />
        </div>
        <Phone src="/landing/screen-today.jpg" alt="Showup iPhone app Today screen" className={styles.devicesPhone} />
      </div>
      <div className={styles.appButtons}>
        <button type="button" className={styles.pill} onClick={() => setNote('The iPhone app is coming to the App Store soon. Start on the web today and your streak carries over.')}>
          <PhoneGlyph />Download for iPhone
        </button>
        <a href={START} className={styles.pillOutline}>Open the web app</a>
      </div>
      <p className={styles.appNote} role="status" aria-live="polite">{note}</p>
    </section>
  );
}

function FinalCta() {
  const [openDemo, demoModal] = useDemo();
  return (
    <section className={styles.final} aria-labelledby="final-title">
      <h2 id="final-title" className={styles.finalTitle}><span className={styles.gradientText}>Just show up.</span></h2>
      <p className={styles.lead}>Start today. Your crew will notice.</p>
      <div className={styles.ctaRow}>
        <a href={START} className={styles.pill}>Start free</a>
        <button type="button" className={styles.pillOutline} onClick={openDemo}><PlayGlyph />Watch the demo</button>
      </div>
      {demoModal}
    </section>
  );
}

function Footer() {
  return (
    <footer className={styles.footer}>
      <div className={styles.footerTop}>
        <div className={styles.footerBrand}>
          <Logo small />
          <p>Showup helps you keep turning up, with a streak your friends can see.</p>
          <a href={START} className={styles.pillSmall}>Get started</a>
        </div>
        <nav className={styles.footerCols} aria-label="Footer">
          <div>
            <h3>Product</h3>
            <a href="#how">How it works</a>
            <a href="#features">Features</a>
            <a href="#features">Rep Royale</a>
            <a href="#features">Transformation reel</a>
          </div>
          <div>
            <h3>Get the app</h3>
            <a href="#apps">iPhone</a>
            <a href={START}>Web app</a>
            <a href={SIGN_IN}>Sign in</a>
          </div>
          <div>
            <h3>Company</h3>
            <a href="https://zevora.io" target="_blank" rel="noopener noreferrer">Zevora Labs</a>
            <a href="mailto:hello@zevora.io">Contact</a>
          </div>
        </nav>
      </div>
      <div className={styles.wordmark} aria-hidden="true">showup</div>
      <div className={styles.footerBottom}>
        <span>© 2026 Zevora Labs Pvt Ltd. Made in Kerala.</span>
        <span className={styles.footerLegal}><span>Privacy</span><span>Terms</span></span>
      </div>
    </footer>
  );
}

export default function Landing() {
  useEffect(() => {
    const html = document.documentElement;
    html.classList.add('is-landing');
    return () => html.classList.remove('is-landing');
  }, []);

  return (
    <div className={styles.page}>
      <a href="#main" className={styles.skip}>Skip to content</a>
      <Header />
      <main id="main">
        <Hero />
        <Statement />
        <HowItWorks />
        <Features />
        <Apps />
        <FinalCta />
      </main>
      <Footer />
    </div>
  );
}
