'use client';

import { useEffect } from 'react';
import styles from './not-found.module.css';

export default function NotFound() {
  useEffect(() => {
    const html = document.documentElement;
    html.classList.add('is-landing');
    return () => html.classList.remove('is-landing');
  }, []);

  return (
    <div className={styles.page}>
      <header className={styles.header}>
        <a href="/" className={styles.logo} aria-label="Showup home">
          <img src="/brand/showup-mark.png" alt="" width={30} height={30} />
          <span>showup</span>
        </a>
      </header>
      <main className={styles.main}>
        <p className={styles.code} aria-hidden="true">404</p>
        <h1 className={styles.title}>This page skipped <span className={styles.gradient}>leg day.</span></h1>
        <p className={styles.lead}>We couldn’t find what you were looking for. It may have moved, or the link has a typo.</p>
        <div className={styles.actions}>
          <a href="/" className={styles.pill}>Back home</a>
          <a href="/#Main" className={styles.pillOutline}>Open the app</a>
        </div>
      </main>
    </div>
  );
}
