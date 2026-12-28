import { Phrases } from '../phrases';

const RATE = 16000;
const tone = (ms: number, amp: number) => Int16Array.from({ length: (RATE * ms) / 1000 }, (_, i) => Math.round(amp * Math.sin(i / 6)));
const feed = (p: Phrases, s: Int16Array, by = 777) => { const out: Int16Array[] = []; for (let i = 0; i < s.length; i += by) out.push(...p.push(s.slice(i, i + by))); return out; };

test('two phrases with a pause between them come out one at a time, while still listening', () => {
  const p = new Phrases(RATE);
  expect(feed(p, tone(1000, 60))).toHaveLength(0);
  expect(feed(p, tone(1200, 7000))).toHaveLength(0);
  expect(p.peek()!.length / RATE).toBeGreaterThan(1.1);
  const first = feed(p, tone(900, 60));
  expect(first).toHaveLength(1);
  expect(first[0].length / RATE).toBeGreaterThan(1.2);
  expect(p.peek()).toBeNull();
  feed(p, tone(800, 7000));
  expect(p.flush()!.length / RATE).toBeGreaterThan(0.75);
  expect(p.flush()).toBeNull();
});

test('silence and a click give nothing', () => {
  const p = new Phrases(RATE);
  expect(feed(p, tone(3000, 80))).toHaveLength(0);
  feed(p, tone(50, 9000));
  expect(feed(p, tone(2000, 80))).toHaveLength(0);
  expect(p.flush()).toBeNull();
});

test('someone who never pauses is still written down', () => {
  const p = new Phrases(RATE, 700, 5000);
  expect(feed(p, tone(11000, 7000)).length).toBe(2);
});
