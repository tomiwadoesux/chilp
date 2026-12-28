import * as FS from 'expo-file-system/legacy';
import type { Turn } from './engine/pipeline';
import type { ListState } from './core/types';

/**
 * Every turn is logged locally as one JSON line: what was said, the list
 * before, the ops, the list after, and every timing. This file is the
 * test set and, later, the fine-tuning data. Nothing leaves the phone
 * unless the person exports it.
 */
const file = () => `${FS.documentDirectory}sessions.jsonl`;

export async function logTurn(before: ListState, turn: Turn): Promise<void> {
  const line = JSON.stringify({
    at: new Date().toISOString(),
    said: turn.utterance,
    before: before.items.map((i) => ({ name: i.name, checked: i.checked })),
    ops: turn.ops,
    applied: turn.result.applied,
    rejected: turn.result.rejected,
    after: turn.result.state.items.map((i) => ({ name: i.name, checked: i.checked, section: i.section })),
    timing: turn.timing,
    raw: turn.raw,
  });
  await append(line);
}

/** One request to the cloud brain: what was said, what it answered, and what came of it. */
export const logSaid = (said: string, acts: unknown, note: string): Promise<void> => append(JSON.stringify({ at: new Date().toISOString(), said, acts, note }));

async function append(line: string): Promise<void> {
  try {
    const info = await FS.getInfoAsync(file());
    const prev = info.exists ? await FS.readAsStringAsync(file()) : '';
    await FS.writeAsStringAsync(file(), prev + line + '\n');
  } catch {
    // logging is best-effort
  }
}

export async function readLog(): Promise<string> {
  const info = await FS.getInfoAsync(file());
  return info.exists ? FS.readAsStringAsync(file()) : '';
}

export async function clearLog(): Promise<void> {
  await FS.deleteAsync(file(), { idempotent: true });
}

export function logPath(): string {
  return file();
}
