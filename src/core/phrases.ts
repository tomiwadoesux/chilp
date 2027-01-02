/**
 * Cuts live microphone audio into phrases at the pauses, so each one can be written down
 * while the person is still talking. Works on int16 mono samples in 50 ms steps.
 */
export class Phrases {
  private kept: Int16Array[] = [];
  private rest = new Int16Array(0);
  private voiced = 0;
  private quiet = 0;
  private total = 0;
  private floor = 200;
  /** Counts the phrases cut so far. */
  count = 0;

  constructor(private rate = 16000, private pauseMs = 700, private maxMs = 25000) {}

  push(chunk: Int16Array): Int16Array[] {
    const out: Int16Array[] = [];
    const size = Math.round(this.rate / 20);
    let all = chunk;
    if (this.rest.length) { all = new Int16Array(this.rest.length + chunk.length); all.set(this.rest); all.set(chunk, this.rest.length); }
    let at = 0;
    for (; at + size <= all.length; at += size) {
      const done = this.step(all.slice(at, at + size));
      if (done) out.push(done);
    }
    this.rest = all.slice(at);
    return out;
  }

  /** What has been said of the phrase still going on, once there is enough of it to read. */
  peek(): Int16Array | null {
    return this.voiced >= 600 ? this.join() : null;
  }

  /** The words still in hand when the mic is turned off. */
  flush(): Int16Array | null {
    return this.voiced >= 150 ? this.cut() : null;
  }

  private step(s: Int16Array): Int16Array | null {
    let sum = 0;
    for (let i = 0; i < s.length; i++) sum += s[i] * s[i];
    const rms = Math.sqrt(sum / s.length);
    const loud = rms > Math.max(350, this.floor * 2.5);
    // The room's own noise: quick to fall, slow to rise.
    this.floor = rms < this.floor ? this.floor * 0.7 + rms * 0.3 : Math.min(900, this.floor + (rms - this.floor) * 0.005);
    this.kept.push(s); this.total += 50;
    if (loud) { this.voiced += 50; this.quiet = 0; } else this.quiet += 50;
    // A click or a cough is not a phrase. Until someone speaks, only the last moment is kept, so no first letter is lost.
    if (this.voiced < 150 && this.quiet >= 300) { this.kept = this.kept.slice(-6); this.total = this.kept.length * 50; this.voiced = 0; return null; }
    // The longer someone has been talking, the less silence it takes to call the phrase done: a list item is its own phrase
    // after 420 ms, and a long sentence after 300 ms, so words land while the next thing is being said.
    const need = this.voiced >= 2500 ? Math.min(this.pauseMs, 300) : this.voiced >= 900 ? Math.min(this.pauseMs, 420) : this.pauseMs;
    if ((this.voiced >= 150 && this.quiet >= need) || this.total >= this.maxMs) return this.cut();
    return null;
  }

  private join(): Int16Array {
    const out = new Int16Array(this.kept.reduce((a, k) => a + k.length, 0));
    let at = 0;
    for (const k of this.kept) { out.set(k, at); at += k.length; }
    return out;
  }

  private cut(): Int16Array {
    const out = this.join();
    this.kept = []; this.total = 0; this.voiced = 0; this.quiet = 0; this.count += 1;
    return out;
  }
}
