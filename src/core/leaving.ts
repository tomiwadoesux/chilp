/**
 * The words that end a talk when said on their own: "stop", "bye", "that's all", "done". Inside a sentence they are ordinary
 * words and get written. A lone one in a written note (a poem, a text) could still be a line of it, so there it is written and
 * the app asks "Stop too?" (board 32e).
 */
const WORDS = new Set(['stop', 'stop listening', 'stop now', 'okay stop', 'ok stop', 'bye', 'goodbye', 'bye bye', 'that\'s all', 'thats all', 'that is all', 'that\'s it', 'thats it', 'done', 'i\'m done', 'im done', 'all done', 'that\'ll do', 'thank you that\'s all', 'thanks that\'s all', 'over and out', 'end']);

/** The leaving word in `said`, when `said` is only that word (punctuation aside), else null. */
export function leavingWord(said: string): string | null {
  const t = said.trim().toLowerCase().replace(/^[\s"“”'.,!?]+|[\s"“”'.,!?]+$/g, '').replace(/[’]/g, '\'').replace(/\s+/g, ' ');
  return WORDS.has(t) ? t : null;
}

/** Whether a lone leaving word could be a line of the note it was said into: only a poem or a text, never a list. */
export function couldBeALine(kind: string | undefined): boolean { return kind === 'poem' || kind === 'text'; }
