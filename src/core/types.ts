export type Item = {
  id: string;
  name: string;
  qty?: string;
  checked: boolean;
  section?: string;
};

export type ListState = {
  title: string;
  items: Item[];
  grouped: boolean;
};

/** The only thing the model is allowed to emit: a short list of operations. */
export type Op =
  | { op: 'add'; items: { name: string; qty?: string }[] }
  | { op: 'check'; items: string[] }
  | { op: 'uncheck'; items: string[] }
  | { op: 'remove'; items: string[] }
  | { op: 'rename'; from: string; to: string; qty?: string }
  | { op: 'move'; item: string; to: 'top' | 'bottom' }
  | { op: 'regroup'; by: 'section' | 'none' }
  | { op: 'clear' }
  | { op: 'undo' }
  | { op: 'noop'; reason?: string };

export type OpResult = {
  state: ListState;
  applied: Op[];
  rejected: { op: Op; reason: string }[];
};

export type Timing = {
  sttMs?: number;
  routeMs?: number;
  prefillMs?: number;
  decodeMs?: number;
  totalMs: number;
  source: 'code' | 'model';
  promptTokens?: number;
  outputTokens?: number;
};
