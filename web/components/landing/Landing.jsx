'use client';

import { useEffect, useRef } from 'react';
import styles from './landing.module.css';

const START = '/#Onboarding';
const SIGN_IN = '/#SignIn';

function useReveal() {
  const root = useRef(null);
  useEffect(() => {
    const html = document.documentElement;
    html.classList.add('is-landing');
    const nodes = root.current ? [...root.current.querySelectorAll('[data-reveal]')] : [];
    const reduce = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches;
    if (reduce || !('IntersectionObserver' in window)) {
      nodes.forEach((node) => node.setAttribute('data-in', ''));
      return () => html.classList.remove('is-landing');
    }
    const observer = new IntersectionObserver((entries) => {
      entries.forEach((entry) => {
        if (entry.isIntersecting) { entry.target.setAttribute('data-in', ''); observer.unobserve(entry.target); }
      });
    }, { rootMargin: '0px 0px -8% 0px', threshold: 0.12 });
    nodes.forEach((node) => observer.observe(node));
    return () => { observer.disconnect(); html.classList.remove('is-landing'); };
  }, []);
  return root;
}

function Phone({ src, alt, className = '', priority = false }) {
  return (
    <div className={`${styles.phone} ${className}`}>
      <img src={src} alt={alt} width={780} height={1688} loading={priority ? 'eager' : 'lazy'} decoding="async" />
    </div>
  );
}

function Logo() {
  return (
    <a href="/" className={styles.logo} aria-label="Showup home">
      <img src="/brand/showup-mark.png" alt="" width={30} height={30} />
      <span>showup</span>
    </a>
  );
}

function Arrow() {
  return <svg width="16" height="16" viewBox="0 0 16 16" aria-hidden="true"><path d="M3 8h9m-4-4 4 4-4 4" fill="none" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" strokeLinejoin="round" /></svg>;
}

export default function Landing() {
  const root = useReveal();

  return (
    <div className={styles.page} ref={root}>
      <header className={styles.nav}>
        <div className={styles.navInner}>
          <Logo />
          <nav className={styles.navLinks} aria-label="Sections">
            <a href="#how">How it works</a>
            <a href="#features">Features</a>
            <a href="#everywhere">iPhone &amp; web</a>
          </nav>
          <div className={styles.navActions}>
            <a href={SIGN_IN} className={styles.navSignIn}>Sign in</a>
            <a href={START} className={styles.btnSmall}>Get started</a>
          </div>
        </div>
      </header>

      <main>
        {/* 1 — The problem */}
        <section className={styles.hero} aria-labelledby="hero-title">
          <div className={styles.heroCopy}>
            <p className={styles.eyebrow} data-reveal>For everyone who has started the gym more than once</p>
            <h1 id="hero-title" className={styles.heroTitle} data-reveal>
              You don’t quit the gym.<br /><span>You just stop showing up.</span>
            </h1>
            <p className={styles.heroLead} data-reveal>
              One busy Monday becomes a quiet month, and nobody notices. Showup makes sure someone does:
              a daily check-in, a streak you won’t want to break, and a crew that sees when you skip.
            </p>
            <div className={styles.heroCtas} data-reveal>
              <a href={START} className={styles.btn}>Get started <Arrow /></a>
              <a href={SIGN_IN} className={styles.btnGhost}>I have an account</a>
            </div>
            <ol className={styles.fade} aria-label="How a gym habit usually fades" data-reveal>
              <li><b>Day 1</b><span>Motivated</span></li>
              <li><b>Day 9</b><span>“Busy week”</span></li>
              <li><b>Day 17</b><span>Gone</span></li>
              <li className={styles.fadeFix}><b>With Showup</b><span>Day 23 and counting</span></li>
            </ol>
          </div>
          <div className={styles.heroVisual} data-reveal>
            <div className={styles.heroGlow} aria-hidden="true" />
            <Phone src="/landing/screen-today.jpg" alt="Showup Today screen: a 23-day streak, slide to check in, and the daily checklist" priority className={styles.heroPhone} />
            <div className={`${styles.chip} ${styles.chipA}`} aria-hidden="true"><i className={styles.dot} />Rahul checked in · 6:42 PM</div>
            <div className={`${styles.chip} ${styles.chipB}`} aria-hidden="true"><b>+15</b> points · protein goal hit</div>
          </div>
        </section>

        {/* 2 — The core loop */}
        <section id="how" className={styles.loop} aria-labelledby="loop-title">
          <div className={styles.loopInner}>
            <div className={styles.loopHead} data-reveal>
              <p className={styles.eyebrowDark}>How it works</p>
              <h2 id="loop-title" className={styles.h2Dark}>One photo a day.<br />A crew that notices.</h2>
            </div>
            <div className={styles.loopGrid}>
              <ol className={styles.steps}>
                <li data-reveal>
                  <span className={styles.stepNum}>01</span>
                  <h3>Check in</h3>
                  <p>After training, snap one photo. That’s the whole job. It takes ten seconds and it counts as showing up.</p>
                </li>
                <li data-reveal>
                  <span className={styles.stepNum}>02</span>
                  <h3>Keep the streak</h3>
                  <p>Every day you show up adds to your streak. A short daily checklist (check in, meals, protein, move) earns points and levels.</p>
                </li>
                <li data-reveal>
                  <span className={styles.stepNum}>03</span>
                  <h3>Your crew sees it</h3>
                  <p>Your friends see who’s in tonight and who went quiet. One tap nudges them. Skipping gets harder when people notice.</p>
                </li>
              </ol>
              <div className={styles.loopPhones} data-reveal>
                <Phone src="/landing/screen-today.jpg" alt="Today screen with streak and daily checklist" className={styles.loopPhoneBack} />
                <Phone src="/landing/screen-crew.jpg" alt="Crew screen: tonight’s leg day, who is in, and the streak leaderboard" className={styles.loopPhoneFront} />
              </div>
            </div>
          </div>
        </section>

        {/* 3 — Add-ons */}
        <section id="features" className={styles.features} aria-labelledby="features-title">
          <div className={styles.sectionHead} data-reveal>
            <p className={styles.eyebrow}>Everything around the habit</p>
            <h2 id="features-title" className={styles.h2}>The extras make showing up fun.</h2>
          </div>

          <div className={styles.bento}>
            <article className={`${styles.card} ${styles.cardRoyale}`} data-reveal>
              <div className={styles.cardCopy}>
                <h3>Rep Royale</h3>
                <p>Live battles with your crew. Prop your phone up and the camera counts every squat, push-up and jumping jack. Most reps in 60 seconds wins.</p>
              </div>
              <div className={styles.royale} aria-hidden="true">
                <div className={styles.royaleTop}><span><i className={styles.liveDot} />LIVE · SQUATS</span><span className={styles.timer}>0:41</span></div>
                <div className={styles.royaleCount}>27<small>reps · 1st</small></div>
                <svg className={styles.skeleton} viewBox="0 0 120 150">
                  <g stroke="rgba(255,255,255,.55)" strokeWidth="2.5" fill="none" strokeLinecap="round">
                    <path d="M60 22v40M60 34l-22 10-8 18M60 34l22 10 8 18M60 62l-16 22 4 30M60 62l16 22-4 30" />
                  </g>
                  <g fill="#5B3BFF" stroke="#fff" strokeWidth="1.5">
                    {[[60,14],[60,34],[38,44],[30,62],[82,44],[90,62],[60,62],[44,84],[48,114],[76,84],[72,114]].map(([x, y]) => <circle key={`${x}-${y}`} cx={x} cy={y} r="4" />)}
                  </g>
                </svg>
                <ul className={styles.board}>
                  <li className={styles.boardYou}><span>1</span>You<b>27</b></li>
                  <li><span>2</span>Rahul<b>24</b></li>
                  <li><span>3</span>Ameen<b>19</b></li>
                </ul>
              </div>
            </article>

            <article className={`${styles.card} ${styles.cardMeal}`} data-reveal>
              <div className={styles.cardCopy}>
                <h3>Meals from a photo</h3>
                <p>Take a picture of your plate. Showup estimates calories and protein, and you can adjust anything before you save it.</p>
              </div>
              <div className={styles.mealShot}>
                <img src="/assets/meal.jpg" alt="A plate of grilled chicken, rice, egg and salad being logged" width={1000} height={1000} loading="lazy" />
                <div className={styles.mealResult} aria-hidden="true">
                  <span>Estimated from your photo</span>
                  <b>640 kcal</b>
                  <div className={styles.macros}><i>48 g protein</i><i>62 g carbs</i><i>21 g fat</i></div>
                </div>
              </div>
            </article>

            <article className={`${styles.card} ${styles.cardBuddy}`} data-reveal>
              <div className={styles.cardCopy}>
                <h3>Buddy, your AI coach</h3>
                <p>Knows your plan, your streak and what you ate today.</p>
              </div>
              <div className={styles.chat} aria-hidden="true">
                <p className={styles.me}>Skipped yesterday. Leg day or rest?</p>
                <p className={styles.bot}>Legs. You rested Tuesday and you’re 67 g short on protein — add eggs after.</p>
              </div>
            </article>

            <article className={`${styles.card} ${styles.cardMap}`} data-reveal>
              <div className={styles.cardCopy}>
                <h3>Things to join nearby</h3>
                <p>Runs, open mats, turf games and gym sessions near you, on a map. Host your own in seconds.</p>
              </div>
              <div className={styles.shotCrop}>
                <img src="/landing/screen-discover.jpg" alt="Discover map with nearby runs, combat and gym sessions around Thrissur" width={696} height={523} loading="lazy" />
              </div>
            </article>

            <article className={`${styles.card} ${styles.cardReel}`} data-reveal>
              <div className={styles.cardCopy}>
                <h3>Your transformation reel</h3>
                <p>Every check-in photo, cut to the beat with music. Day 1 next to today, ready to post.</p>
              </div>
              <div className={styles.reelShot}>
                <img src="/landing/screen-reel.jpg" alt="Transformation reel ending: day 1 beside day 29, 23-day streak, Just show up" width={646} height={1148} loading="lazy" />
              </div>
            </article>
          </div>
        </section>

        {/* 4 — iPhone + web, final CTA */}
        <section id="everywhere" className={styles.everywhere} aria-labelledby="everywhere-title">
          <div className={styles.sectionHead} data-reveal>
            <p className={styles.eyebrow}>On iPhone and the web</p>
            <h2 id="everywhere-title" className={styles.h2}>Same streak, wherever you are.</h2>
            <p className={styles.sub}>A native iPhone app built with SwiftUI, and the full app in your browser at showup.zevora.io. Sign in on either and everything is there.</p>
          </div>
          <div className={styles.devices} data-reveal>
            <div className={styles.laptop}>
              <div className={styles.laptopBar} aria-hidden="true"><i /><i /><i /><span>showup.zevora.io</span></div>
              <img src="/landing/screen-desktop.jpg" alt="Showup on the web: the Today dashboard with streak, protein and daily checklist" width={1600} height={1002} loading="lazy" />
            </div>
            <Phone src="/landing/screen-meals.jpg" alt="Showup on a phone: meals and protein for the day" className={styles.devicesPhone} />
          </div>
          <ul className={styles.platforms} data-reveal>
            <li><svg width="18" height="18" viewBox="0 0 24 24" aria-hidden="true"><rect x="6" y="2" width="12" height="20" rx="3" fill="none" stroke="currentColor" strokeWidth="1.6" /><path d="M10 18.5h4" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" /></svg>iPhone app</li>
            <li><svg width="18" height="18" viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="9" fill="none" stroke="currentColor" strokeWidth="1.6" /><path d="M3 12h18M12 3c3 3.2 3 14.8 0 18M12 3c-3 3.2-3 14.8 0 18" fill="none" stroke="currentColor" strokeWidth="1.6" /></svg>showup.zevora.io</li>
          </ul>

          <div className={styles.final} data-reveal>
            <h2 className={styles.finalTitle}>Just show up.</h2>
            <p>Ten seconds a day. Bring two friends.</p>
            <div className={styles.heroCtas}>
              <a href={START} className={styles.btnLight}>Open the web app <Arrow /></a>
              <a href={SIGN_IN} className={styles.btnGhostDark}>Sign in</a>
            </div>
          </div>
        </section>
      </main>

      <footer className={styles.footer}>
        <Logo />
        <span>© 2026 Zevora Labs</span>
      </footer>
    </div>
  );
}
