/**
 * Voice evaluation. `list` prints the test utterances; `score <tsv>` reads
 * id \t voice \t seconds \t transcript and reports how the speech model and
 * the router did, end to end, against the test set.
 */
import { readFileSync } from 'fs';
import { TEST_SET } from '../src/core/testset';
import { route } from '../src/core/router';
import { applyOps, emptyList } from '../src/core/ops';
import type { Op } from '../src/core/types';

const norm = (s: string) => s.toLowerCase().replace(/[^a-z0-9\s']/g, ' ').replace(/\s+/g, ' ').trim();
function wer(ref: string, hyp: string): number {
  const a = norm(ref).split(' '), b = norm(hyp).split(' ');
  const d = Array.from({ length: a.length + 1 }, (_, i) => [i, ...Array(b.length).fill(0)]);
  for (let j = 0; j <= b.length; j++) d[0][j] = j;
  for (let i = 1; i <= a.length; i++) for (let j = 1; j <= b.length; j++)
    d[i][j] = Math.min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1));
  return d[a.length][b.length] / Math.max(1, a.length);
}
const listOf = (names: string[]) => applyOps(emptyList(), names.length ? [{ op: 'add', items: names.map((name) => ({ name })) }] : []).state;
const shape = (names: string[], ops: Op[] | null) => {
  if (!ops) return null;
  const s = applyOps(listOf(names), ops).state;
  return JSON.stringify(s.items.map((i) => [i.name.toLowerCase(), i.checked, i.qty ?? '', i.section ?? '']));
};

const mode = process.argv[2];
if (mode === 'list') {
  for (const c of TEST_SET) console.log(`${c.id}\t${c.say}`);
} else {
  const rows = readFileSync(process.argv[3], 'utf8').split('\n').filter(Boolean).map((l) => l.split('\t'));
  const byVoice: Record<string, { n: number; wer: number; exact: number; codeN: number; codeOk: number; secs: number; fails: string[] }> = {};
  for (const [id, voice, secs, heard = ''] of rows) {
    const c = TEST_SET.find((t) => t.id === id); if (!c) continue;
    const v = (byVoice[voice] ??= { n: 0, wer: 0, exact: 0, codeN: 0, codeOk: 0, secs: 0, fails: [] });
    v.n++; v.wer += wer(c.say, heard); v.secs += Number(secs) || 0;
    if (norm(c.say) === norm(heard)) v.exact++;
    if (c.via === 'code') {
      v.codeN++;
      // end to end: does what was HEARD produce the same list as what was SAID?
      const want = shape(c.list, c.expect), got = shape(c.list, route(heard));
      if (want === got) v.codeOk++; else v.fails.push(`${id}: said "${c.say}" | heard "${heard.trim()}"`);
    }
  }
  const out: string[] = ['## Voice evaluation (Parakeet on CPU, test-set utterances)', '', '| Voice | Clips | Word error | Heard exactly | List correct end to end | Avg transcribe time |', '| --- | --- | --- | --- | --- | --- |'];
  for (const [voice, v] of Object.entries(byVoice))
    out.push(`| ${voice} | ${v.n} | ${(100 * v.wer / v.n).toFixed(1)}% | ${v.exact}/${v.n} | ${v.codeOk}/${v.codeN} (${(100 * v.codeOk / Math.max(1, v.codeN)).toFixed(0)}%) | ${(v.secs / v.n).toFixed(2)} s |`);
  out.push('', '### Misses');
  for (const [voice, v] of Object.entries(byVoice)) { out.push(`**${voice}**`); for (const f of v.fails) out.push(`- ${f}`); if (!v.fails.length) out.push('- none'); }
  console.log(out.join('\n'));
}
