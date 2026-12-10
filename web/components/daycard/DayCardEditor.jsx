'use client';

import Link from 'next/link';
import { useEffect, useMemo, useRef, useState } from 'react';
import { ArrowLeft, Check, Download, ImagePlus, Share2, Sparkles } from 'lucide-react';
import { DAYCARD_LAYOUTS } from '../../lib/daycard/config';
import { useDayCardData } from '../../lib/daycard/live';
import { downloadDayCard, photoBrightness, shareDayCard } from '../../lib/daycard/canvas';
import styles from './DayCardEditor.module.css';

const INITIAL_FIELDS = ['workout', 'time', 'lift', 'reps', 'streak', 'crew'];

export default function DayCardEditor() {
  const { stats: DAYCARD_STATS, captions: DAYCARD_CAPTIONS, photo: latestPhoto, day: streakDay } = useDayCardData();
  const [photo, setPhoto] = useState('');
  const [layout, setLayout] = useState('stats');
  const [size, setSize] = useState('feed');
  const [selected, setSelected] = useState(INITIAL_FIELDS);
  const [textColor, setTextColor] = useState('auto');
  const [brightness, setBrightness] = useState(0.35);
  const [tone, setTone] = useState('Hype');
  const [message, setMessage] = useState('');
  const [busy, setBusy] = useState(false);
  const inputRef = useRef(null);

  useEffect(() => {
    const queryPhoto = new URLSearchParams(window.location.search).get('photo');
    if (queryPhoto?.startsWith('/assets/')) {
      setPhoto(queryPhoto);
      return;
    }
    try {
      const stored = window.localStorage.getItem('showupDayCardPhoto') || window.sessionStorage.getItem('showupDayCardPhoto') || '';
      if (stored) setPhoto(stored);
    } catch {
      /* storage unavailable */
    }
  }, []);
  useEffect(() => { if (latestPhoto) setPhoto((current) => current || latestPhoto); }, [latestPhoto]);

  useEffect(() => {
    let current = true;
    photoBrightness(photo, layout).then((value) => { if (current) setBrightness(value); }).catch(() => { if (current) setBrightness(0.35); });
    return () => { current = false; };
  }, [photo, layout]);

  const visibleStats = useMemo(() => selected.map((id) => DAYCARD_STATS.find((item) => item.id === id)).filter(Boolean), [selected, DAYCARD_STATS]);
  const ink = textColor === 'auto' ? (brightness > 0.57 ? '#0A0A0A' : '#FFFFFF') : textColor === 'black' ? '#0A0A0A' : '#FFFFFF';
  const scrimColor = ink === '#FFFFFF' ? '0,0,0' : '255,255,255';
  const pro = DAYCARD_LAYOUTS.find((item) => item.id === layout)?.kind === 'Pro';

  function choosePhoto(file) {
    if (!file) return;
    if (!file.type.startsWith('image/')) { setMessage('Choose an image file to use as your check-in photo.'); return; }
    if (file.size > 12 * 1024 * 1024) { setMessage('Choose a photo under 12 MB.'); return; }
    const reader = new FileReader();
    reader.onload = () => {
      const dataUrl = String(reader.result || '');
      setPhoto(dataUrl);
      setMessage('');
      try { window.localStorage.setItem('showupDayCardPhoto', dataUrl); } catch { setMessage('Photo loaded. It will be cleared when you leave this page.'); }
    };
    reader.onerror = () => setMessage('This photo could not be opened. Choose another image.');
    reader.readAsDataURL(file);
  }

  function toggleStat(id) {
    setMessage('');
    setSelected((current) => {
      if (current.includes(id)) return current.filter((item) => item !== id);
      if (current.length >= 6) { setMessage('Choose up to six stats. Turn one off to add another.'); return current; }
      return [...current, id];
    });
  }

  const exportOptions = { source: photo, layout, size, color: textColor, brightness, stats: DAYCARD_STATS, selected, caption: DAYCARD_CAPTIONS[tone] };
  async function exportCard(action) {
    if (!photo) { inputRef.current?.click(); setMessage('Add your check-in photo to finish the card.'); return; }
    setBusy(true);
    setMessage('');
    try {
      if (action === 'share') {
        const result = await shareDayCard(exportOptions);
        if (result === 'downloaded') setMessage('Sharing is not available here. Your PNG has been downloaded.');
        else if (result === 'shared') setMessage('Day Card shared.');
      } else {
        await downloadDayCard(exportOptions);
        setMessage('PNG saved to your downloads.');
      }
    } catch (error) {
      setMessage(error?.message || 'The Day Card could not be exported. Try another photo.');
    } finally {
      setBusy(false);
    }
  }

  const previewStyle = { aspectRatio: size === 'story' ? '9 / 16' : '4 / 5' };
  const posterTop = layout === 'swiss' ? <div className={styles.swissHead}><span>DAYS SHOWING UP</span><strong>{streakDay}</strong></div> : null;

  return <main className={styles.studio}>
    <header className={styles.topBar}>
      <Link className={styles.backLink} href="/" aria-label="Back to Showup"><ArrowLeft size={18} /><span>Today</span></Link>
      <div className={styles.wordmark}>SHOWUP <span>DAY CARD</span></div>
      <div className={styles.topActions}><span className={styles.saveStatus}><i />Photo stays on this device</span><button className={styles.shareTop} type="button" disabled={busy} onClick={() => exportCard('share')}><Share2 size={16} />Share</button></div>
    </header>

    <div className={styles.workspace}>
      <section className={styles.previewColumn} aria-label="Day Card preview">
        <div className={styles.previewHeading}><div><h1>Your day, your card.</h1><p>Your photo stays as shot. The layout sits on top.</p></div><div className={styles.sizePicker} role="group" aria-label="Export size">
          {[['feed', 'Feed'], ['story', 'Story']].map(([id, label]) => <button key={id} type="button" aria-pressed={size === id} onClick={() => setSize(id)}>{label}<small>{id === 'feed' ? '4:5' : '9:16'}</small></button>)}
        </div></div>
        <div className={styles.previewStage}>
          <article className={`${styles.cardPreview} ${size === 'story' ? styles.previewStory : styles.previewFeed} ${styles[`layout_${layout}`]}`} style={previewStyle} aria-label={`${DAYCARD_LAYOUTS.find((item) => item.id === layout)?.name} Day Card, ${size === 'feed' ? 'feed' : 'story'} size`}>
            {layout === 'framed' ? <div className={styles.framePhoto}>{photo && <img src={photo} alt="Your check-in photo, unchanged" />}{!photo && <PhotoPrompt onClick={() => inputRef.current?.click()} />}</div> : layout === 'split' ? <div className={styles.splitPhoto}>{photo && <img src={photo} alt="Your check-in photo, unchanged" />}{!photo && <PhotoPrompt onClick={() => inputRef.current?.click()} />}</div> : layout === 'swiss' ? null : photo ? <img className={styles.cardPhoto} src={photo} alt="Your check-in photo, unchanged" /> : <PhotoPrompt onClick={() => inputRef.current?.click()} />}
            {layout === 'stats' && <div className={styles.statsOverlay} style={{ '--scrim-rgb': scrimColor, '--scrim-strength': brightness > 0.57 ? '.48' : '.8' }}>{visibleStats.map((item) => <PreviewStat key={item.id} item={item} ink={ink} />)}</div>}
            {layout === 'big' && <><div className={styles.bigTopScrim} style={{ '--scrim-rgb': scrimColor, '--scrim-strength': brightness > 0.57 ? '.5' : '.68' }} /><div className={styles.bigBottomScrim} style={{ '--scrim-rgb': scrimColor, '--scrim-strength': brightness > 0.57 ? '.5' : '.74' }} /><div className={styles.bigNumber} style={{ color: ink }}><strong>{streakDay}</strong><span>days showing up</span></div><div className={styles.bigLine} style={{ color: ink }}>{visibleStats.slice(0, 3).map((item) => item.value).join(' · ')}</div></>}
            {layout === 'framed' && <div className={styles.framedDetails}><div className={styles.frameDay}><strong>Day {streakDay}</strong><span>{DAYCARD_STATS.find((i) => i.id === 'date')?.value} · {DAYCARD_STATS.find((i) => i.id === 'workout')?.value}</span></div><div className={styles.framedStats}>{visibleStats.slice(0, 3).map((item) => <PreviewStat key={item.id} item={item} ink="#0A0A0A" />)}</div></div>}
            {layout === 'minimal' && <span className={styles.minimalTag} style={{ color: ink, background: ink === '#FFFFFF' ? 'rgba(10,10,10,.72)' : 'rgba(255,255,255,.84)' }}>DAY {streakDay} · {DAYCARD_STATS.find((item) => item.id === 'workout')?.value.toUpperCase()}</span>}
            {layout === 'swiss' && <><div className={styles.posterImage}>{photo && <img src={photo} alt="Your check-in photo, unchanged" />}{!photo && <PhotoPrompt onClick={() => inputRef.current?.click()} />}</div><div className={styles.posterSwissFooter}>{(DAYCARD_STATS.find((i) => i.id === 'workout')?.value || 'WORKOUT').toUpperCase()} <span>·</span> {DAYCARD_STATS.find((i) => i.id === 'reps')?.value} REPS COUNTED</div></>}
            {layout === 'swiss' && posterTop}
            {layout === 'type' && <><div className={styles.typeScrim} style={{ '--scrim-rgb': scrimColor }} /><div className={styles.typeHead} style={{ color: ink }}><strong>SHOW<br />UP.</strong><span>DAY {streakDay} · {(DAYCARD_STATS.find((i) => i.id === 'date')?.value || '').toUpperCase()}</span></div><div className={styles.typeFoot} style={{ color: ink }}>{visibleStats[0]?.value || 'Push day, done'}</div></>}
            {layout === 'split' && <div className={styles.splitDetails}><span>DAY</span><strong>{streakDay}</strong><b>{(DAYCARD_STATS.find((i) => i.id === 'workout')?.value || 'Workout').toUpperCase()}</b><div>{visibleStats.slice(0, 5).map((item) => <PreviewStat key={item.id} item={item} ink="#0A0A0A" />)}</div></div>}
            {pro && <span className={styles.previewPro}>PRO</span>}
          </article>
          <div className={styles.previewCaption}><span><i className={styles.liveDot} />Live preview</span><small>PNG · {size === 'feed' ? '1080 × 1350' : '1080 × 1920'}</small></div>
        </div>
      </section>

      <aside className={styles.controls}>
        <div className={styles.photoControl}>
          <div><span className={styles.controlEyebrow}>YOUR PHOTO</span><strong>{photo ? 'Check-in photo' : 'Add your check-in photo'}</strong><span>{photo ? 'Used as shot, with a crop only.' : 'Choose a photo from your device.'}</span></div>
          <button type="button" className={styles.photoButton} onClick={() => inputRef.current?.click()}><ImagePlus size={16} />{photo ? 'Replace' : 'Choose photo'}</button>
          <input ref={inputRef} className={styles.fileInput} type="file" accept="image/*" capture="environment" aria-label="Choose your check-in photo" onChange={(event) => { choosePhoto(event.target.files?.[0]); event.target.value = ''; }} />
        </div>

        <section className={styles.controlSection} aria-labelledby="layout-heading"><div className={styles.sectionHead}><h2 id="layout-heading">Layout</h2><span>4 free · 3 Pro</span></div>
          <div className={styles.layoutGrid}>{DAYCARD_LAYOUTS.map((item) => <button key={item.id} type="button" aria-pressed={layout === item.id} className={`${styles.layoutChoice} ${layout === item.id ? styles.layoutSelected : ''}`} onClick={() => setLayout(item.id)}><span className={`${styles.layoutGlyph} ${styles[`glyph_${item.id}`]}`} aria-hidden="true"><i /><i /><i /></span><span className={styles.layoutWords}><strong>{item.name}</strong><small>{item.detail}</small></span>{item.kind === 'Pro' && <span className={styles.proBadge}>PRO</span>}</button>)}</div>
        </section>

        <section className={styles.controlSection} aria-labelledby="show-heading"><div className={styles.sectionHead}><h2 id="show-heading">What to show</h2><span>{selected.length} / 6</span></div><div className={styles.chipGrid}>{DAYCARD_STATS.map((item) => { const active = selected.includes(item.id); return <button key={item.id} type="button" aria-pressed={active} className={`${styles.statChip} ${active ? styles.chipOn : ''}`} onClick={() => toggleStat(item.id)}>{active && <Check size={13} strokeWidth={2.5} />}{item.label}</button>; })}</div></section>

        <section className={styles.controlSection} aria-labelledby="contrast-heading"><div className={styles.sectionHead}><h2 id="contrast-heading">Text colour</h2><span>{textColor === 'auto' ? `Auto · ${ink === '#FFFFFF' ? 'white' : 'black'}` : textColor === 'black' ? 'Black' : 'White'}</span></div><div className={styles.colorChoices} role="group" aria-label="Text colour"><button type="button" aria-pressed={textColor === 'auto'} onClick={() => setTextColor('auto')}>Auto</button><button type="button" aria-pressed={textColor === 'white'} onClick={() => setTextColor('white')}><i className={styles.whiteSwatch} />White</button><button type="button" aria-pressed={textColor === 'black'} onClick={() => setTextColor('black')}><i className={styles.blackSwatch} />Black</button></div></section>

        <section className={styles.controlSection} aria-labelledby="caption-heading"><div className={styles.sectionHead}><h2 id="caption-heading">Caption</h2><span><Sparkles size={13} /> Buddy</span></div><div className={styles.tones} role="group" aria-label="Caption tone">{Object.keys(DAYCARD_CAPTIONS).map((label) => <button key={label} type="button" aria-pressed={tone === label} onClick={() => setTone(label)}>{label}</button>)}</div><p className={styles.captionText}>{DAYCARD_CAPTIONS[tone]}</p></section>

        <div className={styles.exportActions}><button type="button" className={styles.downloadButton} disabled={busy} onClick={() => exportCard('download')}><Download size={16} />Save PNG</button><button type="button" className={styles.primaryButton} disabled={busy} onClick={() => exportCard('share')}><Share2 size={16} />{busy ? 'Preparing…' : 'Share Day Card'}</button></div>
        {message && <p className={styles.notice} role="status">{message}</p>}
        <p className={styles.privacyNote}>Your original photo is never edited. Text and scrim are added only to the exported card.</p>
        <Link className={styles.backToPosted} href="/">Back to Today</Link>
      </aside>
    </div>
  </main>;
}

function PreviewStat({ item, ink }) {
  return <div className={styles.previewStat} style={{ color: ink }}><span>{item.label}</span><strong>{item.value}{item.id === 'reps' && Number(item.value) > 0 ? ' ✓' : ''}</strong></div>;
}

function PhotoPrompt({ onClick }) {
  return <button type="button" className={styles.photoPrompt} onClick={onClick}><span><ImagePlus size={22} /></span><strong>Add your check-in photo</strong><small>Your photo stays on this device</small></button>;
}
