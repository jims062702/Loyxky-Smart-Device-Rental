/**
 * Browser alarm: loops the bundled /sounds/bayad-bisaya.mp3, falls back to
 * speechSynthesis ("Bayad, bayad, bayad, bayad!"). Browsers can NOT force the
 * system volume or block volume keys; that is Android-native only (see Settings).
 */
import { ALARM_TEXT } from './engine';

class WebAlarm {
  private audio: HTMLAudioElement | null = null;
  private active = false;
  private ttsMode = false;
  private stopTimer: number | null = null;
  armed = false;

  private ensureAudio(): HTMLAudioElement {
    if (!this.audio) {
      this.audio = new Audio('/sounds/bayad-bisaya.mp3');
      this.audio.loop = true;
      this.audio.preload = 'auto';
    }
    return this.audio;
  }

  /** Must be called from a user gesture once (iOS/Chrome autoplay policy). */
  async arm(): Promise<boolean> {
    const a = this.ensureAudio();
    try {
      a.muted = true;
      await a.play();
      a.pause();
      a.currentTime = 0;
      a.muted = false;
      this.armed = true;
    } catch {
      this.armed = false;
    }
    return this.armed;
  }

  get isActive() {
    return this.active;
  }

  start() {
    if (this.active) return;
    this.active = true;
    const a = this.ensureAudio();
    a.volume = 1;
    a.currentTime = 0;
    a.play().catch(() => this.startTts());
  }

  stop() {
    this.active = false;
    this.ttsMode = false;
    if (this.stopTimer) window.clearTimeout(this.stopTimer);
    this.stopTimer = null;
    this.audio?.pause();
    if (this.audio) this.audio.currentTime = 0;
    if ('speechSynthesis' in window) window.speechSynthesis.cancel();
  }

  /** Plays the alarm for a few seconds (Test Alarm button). */
  test(ms = 5000) {
    this.stop();
    this.start();
    this.stopTimer = window.setTimeout(() => this.stop(), ms);
  }

  private startTts() {
    if (!('speechSynthesis' in window)) return;
    this.ttsMode = true;
    const speak = () => {
      if (!this.active || !this.ttsMode) return;
      const u = new SpeechSynthesisUtterance(ALARM_TEXT);
      u.lang = 'fil-PH';
      u.rate = 1.05;
      u.volume = 1;
      u.onend = () => window.setTimeout(speak, 250);
      window.speechSynthesis.speak(u);
    };
    speak();
  }

  /** Short two-tone chime for the 10m / 5m reminders. */
  chime(urgent = false) {
    try {
      const Ctx = window.AudioContext || (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext;
      const ctx = new Ctx();
      const notes = urgent ? [988, 740, 988, 740] : [880, 1175];
      notes.forEach((f, i) => {
        const o = ctx.createOscillator();
        const g = ctx.createGain();
        o.frequency.value = f;
        o.type = 'sine';
        g.gain.setValueAtTime(0.0001, ctx.currentTime + i * 0.22);
        g.gain.exponentialRampToValueAtTime(0.6, ctx.currentTime + i * 0.22 + 0.02);
        g.gain.exponentialRampToValueAtTime(0.0001, ctx.currentTime + i * 0.22 + 0.2);
        o.connect(g).connect(ctx.destination);
        o.start(ctx.currentTime + i * 0.22);
        o.stop(ctx.currentTime + i * 0.22 + 0.21);
      });
      window.setTimeout(() => ctx.close(), notes.length * 250 + 200);
    } catch {
      /* audio unavailable */
    }
    if (urgent && 'vibrate' in navigator) navigator.vibrate([400, 150, 400, 150, 600]);
  }

  speak(text: string) {
    if (!('speechSynthesis' in window)) return;
    const u = new SpeechSynthesisUtterance(text);
    u.lang = 'fil-PH';
    window.speechSynthesis.speak(u);
  }
}

export const webAlarm = new WebAlarm();
