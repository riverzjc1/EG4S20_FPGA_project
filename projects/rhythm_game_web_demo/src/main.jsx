import { useEffect, useMemo, useRef, useState } from 'react';
import { createRoot } from 'react-dom/client';
import sunriseBg from './assets/sunrise-pulse-bg.png';
import nightBg from './assets/mint-circuit-bg.png';
import './style.css';

const LANES = ['D', 'F', 'J', 'K'];
const SONGS = [
  { title: 'SUNRISE PULSE', bpm: 132, bg: sunriseBg },
  { title: 'MINT CIRCUIT', bpm: 148, bg: nightBg },
];
const CHART = [0, 1, 3, 2, 0, 2, 1, 3, 1, 0, 3, 2, 0, 1, 2, 3]
  .map((lane, index) => ({ lane, hitAt: 1500 + index * 510 }));

function App() {
  const [screen, setScreen] = useState('title');
  const [songIndex, setSongIndex] = useState(0);
  const [bgIndex, setBgIndex] = useState(0);
  const [now, setNow] = useState(0);
  const [score, setScore] = useState(0);
  const [combo, setCombo] = useState(0);
  const [maxCombo, setMaxCombo] = useState(0);
  const [stats, setStats] = useState({ perfect: 0, good: 0, miss: 0 });
  const [judge, setJudge] = useState('READY');
  const [hitFlash, setHitFlash] = useState(null);
  const [bursts, setBursts] = useState([]);
  const [spectrum, setSpectrum] = useState(Array(18).fill(8));
  const [resolutionTick, setResolutionTick] = useState(0);
  const played = useRef(new Set());
  const startAt = useRef(0);
  const pauseAt = useRef(0);
  const pressed = useRef(new Set());
  const audio = useRef(null);
  const rafAudio = useRef(0);

  const ensureAudio = () => {
    if (audio.current) return audio.current;
    const Ctx = window.AudioContext || window.webkitAudioContext;
    if (!Ctx) return null;
    const ctx = new Ctx();
    const analyser = ctx.createAnalyser();
    analyser.fftSize = 128;
    const master = ctx.createGain();
    master.gain.value = 0.16;
    master.connect(analyser); analyser.connect(ctx.destination);
    audio.current = { ctx, analyser, master, timers: [], oscillators: [] };
    return audio.current;
  };

  const tone = (frequency, duration, type = 'sine', volume = 0.14) => {
    const engine = ensureAudio();
    if (!engine) return;
    const osc = engine.ctx.createOscillator();
    const gain = engine.ctx.createGain();
    const t = engine.ctx.currentTime;
    osc.type = type; osc.frequency.setValueAtTime(frequency, t);
    gain.gain.setValueAtTime(0.0001, t);
    gain.gain.exponentialRampToValueAtTime(volume, t + 0.012);
    gain.gain.exponentialRampToValueAtTime(0.0001, t + duration);
    osc.connect(gain); gain.connect(engine.master); osc.start(t); osc.stop(t + duration + 0.03);
  };

  const stopMusic = () => {
    const engine = audio.current;
    if (!engine) return;
    engine.timers.forEach(clearInterval); engine.timers = [];
    engine.oscillators.forEach(osc => { try { osc.stop(); } catch {} }); engine.oscillators = [];
  };

  const startMusic = (song) => {
    const engine = ensureAudio();
    if (!engine) return;
    engine.ctx.resume(); stopMusic();
    const pad = engine.ctx.createOscillator();
    const padGain = engine.ctx.createGain();
    pad.type = 'triangle'; pad.frequency.value = song.bpm === 132 ? 110 : 123.47;
    padGain.gain.value = 0.055; pad.connect(padGain); padGain.connect(engine.master); pad.start();
    engine.oscillators.push(pad);
    let beat = 0;
    const beatTick = () => {
      tone(beat % 4 === 0 ? 82 : 140, 0.09, 'sine', beat % 4 === 0 ? 0.24 : 0.11);
      if (beat % 2 === 1) tone(440 + (beat % 4) * 90, 0.075, 'square', 0.045);
      beat += 1;
    };
    beatTick(); engine.timers.push(setInterval(beatTick, 60000 / song.bpm));
  };

  const triggerBurst = (lane, kind) => {
    const id = `${performance.now()}-${lane}`;
    setHitFlash(lane); setTimeout(() => setHitFlash(null), 115);
    setBursts(items => [...items, { id, lane, kind }]);
    setTimeout(() => setBursts(items => items.filter(item => item.id !== id)), 520);
  };

  const startGame = () => {
    played.current = new Set(); setResolutionTick(0); startAt.current = performance.now();
    setNow(0); setScore(0); setCombo(0); setMaxCombo(0); setStats({ perfect: 0, good: 0, miss: 0 });
    setJudge('READY'); setBursts([]); startMusic(SONGS[songIndex]); setScreen('play');
  };
  const finish = () => { stopMusic(); setScreen('result'); setJudge('FINISH'); };
  const pauseGame = () => { pauseAt.current = performance.now(); audio.current?.ctx.suspend(); setScreen('pause'); };
  const resumeGame = () => { startAt.current += performance.now() - pauseAt.current; audio.current?.ctx.resume(); setScreen('play'); };

  useEffect(() => {
    const rotation = setInterval(() => setBgIndex(index => (index + 1) % SONGS.length), 8000);
    return () => clearInterval(rotation);
  }, []);

  useEffect(() => {
    if (screen !== 'play') return undefined;
    let raf;
    const loop = (t) => {
      const elapsed = t - startAt.current;
      setNow(elapsed);
      const overdue = CHART.map((_, index) => index).filter(index => !played.current.has(index) && elapsed - CHART[index].hitAt > 170);
      if (overdue.length) {
        overdue.forEach(index => {
          played.current.add(index);
          triggerBurst(CHART[index].lane, 'miss');
        });
        setResolutionTick(tick => tick + 1);
        setStats(s => ({ ...s, miss: s.miss + overdue.length })); setCombo(0); setJudge('MISS');
      }
      if (elapsed > CHART.at(-1).hitAt + 900) { finish(); return; }
      raf = requestAnimationFrame(loop);
    };
    raf = requestAnimationFrame(loop);
    return () => cancelAnimationFrame(raf);
  }, [screen]);

  useEffect(() => {
    const updateSpectrum = () => {
      const analyser = audio.current?.analyser;
      if (analyser) {
        const data = new Uint8Array(analyser.frequencyBinCount);
        analyser.getByteFrequencyData(data);
        setSpectrum(Array.from({ length: 18 }, (_, i) => Math.max(4, data[i + 1] / 2.55)));
      }
      rafAudio.current = requestAnimationFrame(updateSpectrum);
    };
    rafAudio.current = requestAnimationFrame(updateSpectrum);
    return () => cancelAnimationFrame(rafAudio.current);
  }, []);

  useEffect(() => {
    const onKeyDown = (event) => {
      const key = event.key.toLowerCase();
      if (!LANES.map(x => x.toLowerCase()).includes(key) || event.repeat) return;
      event.preventDefault(); pressed.current.add(key);
      if (screen === 'title') { if (key === 'j') setScreen('select'); return; }
      if (screen === 'select') {
        if (key === 'd') setSongIndex(i => (i + SONGS.length - 1) % SONGS.length);
        if (key === 'f') setSongIndex(i => (i + 1) % SONGS.length);
        if (key === 'j') startGame();
        if (key === 'k') setScreen('title');
        return;
      }
      if (screen === 'pause') { if (key === 'j') resumeGame(); if (key === 'k') { stopMusic(); setScreen('select'); } return; }
      if (screen === 'result') { if (key === 'j') setScreen('select'); if (key === 'k') setScreen('title'); return; }
      if (screen !== 'play') return;
      if (pressed.current.has('f') && pressed.current.has('k')) { pauseGame(); return; }
      const lane = LANES.findIndex(letter => letter.toLowerCase() === key);
      const target = CHART.findIndex((note, index) => !played.current.has(index) && note.lane === lane && Math.abs(now - note.hitAt) <= 170);
      if (target < 0) { triggerBurst(lane, 'empty'); tone(230 + lane * 55, 0.055, 'square', 0.04); return; }
      played.current.add(target);
      setResolutionTick(tick => tick + 1);
      const delta = Math.abs(now - CHART[target].hitAt);
      const perfect = delta <= 75;
      setScore(s => s + (perfect ? 1000 : 500));
      setCombo(c => { const next = c + 1; setMaxCombo(m => Math.max(m, next)); return next; });
      setStats(s => perfect ? { ...s, perfect: s.perfect + 1 } : { ...s, good: s.good + 1 });
      setJudge(perfect ? 'PERFECT' : 'GOOD'); triggerBurst(lane, perfect ? 'perfect' : 'good');
      tone(620 + lane * 100, perfect ? 0.12 : 0.09, 'triangle', perfect ? 0.16 : 0.10);
    };
    const onKeyUp = (event) => pressed.current.delete(event.key.toLowerCase());
    window.addEventListener('keydown', onKeyDown); window.addEventListener('keyup', onKeyUp);
    return () => { window.removeEventListener('keydown', onKeyDown); window.removeEventListener('keyup', onKeyUp); };
  }, [screen, now, songIndex]);

  const visibleNotes = useMemo(() => CHART.map((note, index) => ({
    ...note, index, y: ((now - (note.hitAt - 1600)) / 1600) * 94 - 8,
  })).filter(note => !played.current.has(note.index) && note.y > -12 && note.y < 97), [now, resolutionTick]);
  const song = SONGS[songIndex];
  const background = SONGS[screen === 'play' ? songIndex : bgIndex].bg;

  return <main className={`app screen-${screen}`} style={{ '--background': `url(${background})` }}>
    <div className="backdrop" /><header><span className="brand">RHYTHM / FPGA</span><span className="status">WEB INPUT · WEB AUDIO</span></header>
    <section className="hud"><div><small>SCORE</small><strong>{String(score).padStart(7, '0')}</strong></div><div><small>COMBO</small><strong>{String(combo).padStart(3, '0')}</strong></div></section>
    <section className="progress"><small>{song.title}</small><div className="bar"><i style={{ width: `${Math.min(100, now / 93)}%` }} /></div><span>{Math.floor(now / 1000)}.{String(Math.floor(now % 1000 / 10)).padStart(2, '0')}</span><em>BG AUTO · 8S</em></section>
    <section className="spectrum" aria-label="音频频谱显示">{spectrum.map((height, index) => <i key={index} style={{ height: `${height}%` }} />)}</section>
    <section className="stage">
      <div className="lanes">{LANES.map((letter, lane) => <div className={`lane lane-${lane}`} key={letter}>
        {screen === 'play' && visibleNotes.filter(note => note.lane === lane).map(note => <i className="note" key={note.index} style={{ top: `${note.y}%` }} />)}
        {bursts.filter(burst => burst.lane === lane).map(burst => <i className={`burst ${burst.kind}`} key={burst.id} />)}
        <button className={hitFlash === lane ? 'flash' : ''}>{letter}</button>
      </div>)}</div>
      <div className="judgeline" /><div className="judge">{judge}</div>
      {screen === 'title' && <Overlay title="RHYTHM" body="按 J 开始" footer="动态背景自动轮换 · 浏览器音频演示" />}
      {screen === 'select' && <div className="overlay select"><h1>SELECT SONG</h1><div className="songs">{SONGS.map((item, index) => <article className={index === songIndex ? 'active' : ''} key={item.title}><span>{index === songIndex ? 'SELECTED' : `SLOT 0${index + 1}`}</span><h2>{item.title}</h2><p>{item.bpm} BPM · 4 KEYS</p></article>)}</div><p className="hint">D / F 选曲　J 确认　K 返回</p></div>}
      {screen === 'pause' && <Overlay title="PAUSED" body="J 继续　K 返回选曲" footer="F + K 可在游玩时暂停" />}
      {screen === 'result' && <div className="overlay result"><h1>RESULT</h1><strong>{String(score).padStart(7, '0')}</strong><div className="stats"><span>PERFECT <b>{stats.perfect}</b></span><span>GOOD <b>{stats.good}</b></span><span>MISS <b>{stats.miss}</b></span></div><p>MAX COMBO {maxCombo}</p><small>J 返回选曲　K 回到标题</small></div>}
    </section>
    <footer><span>标题：J 开始</span><span>选曲：D/F 选择 · J 确认 · K 返回</span><span>游玩：D/F/J/K 四轨 · F+K 暂停</span></footer>
  </main>;
}

function Overlay({ title, body, footer }) { return <div className="overlay"><h1>{title}</h1><p>{body}</p><small>{footer}</small></div>; }
createRoot(document.getElementById('root')).render(<App />);
