'use client';

import { useState } from 'react';
import { useRouter } from 'next/navigation';
import Link from 'next/link';
import { ArrowLeft, Dumbbell, Users } from 'lucide-react';
import styles from '../../battle/battle.module.css';
import {
  createBattleSupabaseClient,
  errorMessage,
  getOrCreateBattleToken,
  unwrapRpcRow,
} from '../../../lib/battle/client';

export default function JoinBattleClient({ code }) {
  const router = useRouter();
  const [name, setName] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const normalizedCode = String(code || '').trim().toUpperCase();

  async function join(event) {
    event.preventDefault();
    const displayName = name.trim();
    if (!/^[A-HJ-NP-Z]{4}$/.test(normalizedCode)) {
      setError('That join link is not valid. Ask the host for a new code.');
      return;
    }
    if (displayName.length < 1) {
      setError('Add your name so your crew knows it is you.');
      return;
    }

    setBusy(true);
    setError('');
    try {
      const supabase = createBattleSupabaseClient();
      const guestToken = getOrCreateBattleToken(normalizedCode);
      const { data: joinData, error: joinError } = await supabase.rpc('join_royale_battle', {
        p_code: normalizedCode,
        p_display_name: displayName,
        p_guest_token: guestToken,
      });
      if (joinError) throw joinError;
      const joined = unwrapRpcRow(joinData);
      if (!joined?.battle_id || !joined?.player_id) throw new Error('We could not add you to that battle.');
      router.replace('/battle/' + normalizedCode);
    } catch (joinFailure) {
      setError(errorMessage(joinFailure, 'Could not join this battle.'));
      setBusy(false);
    }
  }

  return (
    <main className="device">
      <div className="page screen-view">
        <header className="top">
          <Link className="round-icon" href="/battle" aria-label="Back to Rep Royale">
            <ArrowLeft size={19} />
          </Link>
          <span className="lobby-open"><i className="dot" /> Battle invite</span>
          <span className="round-icon" aria-hidden="true"><Dumbbell size={18} /></span>
        </header>

        <section className="hero" style={{ marginTop: 18 }}>
          <div className="hero-copy">
            <span className="meta">Join link · no install needed</span>
            <h1 className="hero-title">You’re invited</h1>
            <p className="hero-desc">Add your name and you’ll be in the live lobby in a few seconds.</p>
          </div>
          <div className="box" style={{ background: '#1a1a1a', borderColor: '#333', color: 'white' }}>
            <div className="box-copy">
              <span className="hint" style={{ color: '#9a9a9a' }}>BATTLE CODE</span>
              <strong className="code">{normalizedCode}</strong>
            </div>
            <Users size={21} />
          </div>
        </section>

        <form className={styles.hubForm} onSubmit={join}>
          <label className={styles.fieldLabel} style={{ color: '#6b6b6b' }}>
            Display name
            <input
              className={styles.fieldControl}
              style={{ background: 'white', borderColor: '#e8e8e6', color: '#0a0a0a' }}
              value={name}
              onChange={(event) => setName(event.target.value)}
              maxLength={32}
              placeholder="e.g. Jordan"
              autoComplete="nickname"
              autoFocus
              required
            />
          </label>
          {error && <p className={styles.message + ' ' + styles.messageError} role="alert">{error}</p>}
          <button className="button full" type="submit" disabled={busy}>
            <span className="dot" />{busy ? 'Joining…' : 'Join battle'}
          </button>
        </form>
        <p className="small">Your name is visible to everyone in the lobby.</p>
      </div>
    </main>
  );
}
