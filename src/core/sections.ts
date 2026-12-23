import { tokens } from './fuzzy';

/** Grocery store sections. A lookup table, not a model. Nigerian staples included. */
const TABLE: Record<string, string[]> = {
  'Produce': [
    'banana', 'apple', 'orange', 'lemon', 'lime', 'tomato', 'onion', 'pepper', 'garlic', 'ginger',
    'potato', 'yam', 'plantain', 'cassava', 'spinach', 'lettuce', 'cabbage', 'carrot', 'cucumber',
    'avocado', 'mango', 'pineapple', 'watermelon', 'pawpaw', 'papaya', 'grape', 'berry', 'strawberry',
    'ugu', 'ewedu', 'okra', 'okro', 'scotch bonnet', 'ata rodo', 'tatashe', 'bell pepper', 'herb',
    'coriander', 'parsley', 'basil', 'mushroom', 'broccoli', 'cauliflower', 'celery', 'kale', 'sweet potato',
  ],
  'Dairy & eggs': [
    'milk', 'egg', 'butter', 'cheese', 'yogurt', 'yoghurt', 'cream', 'sour cream', 'greek yogurt',
    'margarine', 'evaporated milk', 'peak milk', 'condensed milk',
  ],
  'Meat & fish': [
    'chicken', 'beef', 'goat', 'turkey', 'fish', 'tilapia', 'catfish', 'mackerel', 'titus', 'sardine',
    'shrimp', 'prawn', 'crayfish', 'stockfish', 'dried fish', 'sausage', 'bacon', 'ham', 'lamb', 'pork',
    'ponmo', 'kpomo', 'gizzard', 'suya',
  ],
  'Bakery': ['bread', 'agege bread', 'bagel', 'bun', 'roll', 'croissant', 'cake', 'muffin', 'tortilla', 'pita', 'puff puff'],
  'Pantry': [
    'rice', 'pasta', 'spaghetti', 'noodle', 'indomie', 'flour', 'sugar', 'salt', 'oil', 'vegetable oil',
    'palm oil', 'groundnut oil', 'olive oil', 'bean', 'beans', 'lentil', 'garri', 'semovita', 'semo', 'poundo',
    'amala', 'elubo', 'oat', 'cereal', 'cornflake', 'peanut butter', 'jam', 'honey', 'tomato paste',
    'tin tomato', 'maggi', 'knorr', 'seasoning', 'curry', 'thyme', 'spice', 'ketchup', 'mayonnaise', 'vinegar',
    'soy sauce', 'canned', 'tin', 'sardines', 'baked beans', 'chocolate', 'biscuit', 'cookie', 'cracker',
    'chip', 'crisp', 'chin chin', 'plantain chip', 'groundnut', 'peanut', 'nut', 'raisin', 'custard', 'milo',
    'bournvita', 'ovaltine', 'cocoa',
  ],
  'Beverages': [
    'water', 'coffee', 'tea', 'juice', 'soda', 'coke', 'diet coke', 'pepsi', 'fanta', 'sprite', 'malt',
    'maltina', 'zobo', 'kunu', 'beer', 'wine', 'energy drink', 'lipton', 'green tea',
  ],
  'Frozen': ['ice cream', 'frozen', 'frozen chicken', 'frozen fish', 'frozen pizza', 'frozen pea', 'frozen vegetable', 'ice'],
  'Household': [
    'detergent', 'omo', 'ariel', 'soap', 'bleach', 'hypo', 'sponge', 'tissue', 'toilet paper', 'paper towel',
    'napkin', 'trash bag', 'bin bag', 'foil', 'cling film', 'dish soap', 'morning fresh', 'candle', 'match',
    'battery', 'bulb', 'insecticide', 'raid', 'mop', 'broom',
  ],
  'Personal care': [
    'toothpaste', 'toothbrush', 'shampoo', 'conditioner', 'deodorant', 'lotion', 'body cream', 'razor',
    'sanitary pad', 'pad', 'tampon', 'diaper', 'pampers', 'wipe', 'baby wipe', 'cotton', 'vaseline', 'perfume',
    'bar soap', 'dettol', 'hand wash', 'sanitizer',
  ],
};

const INDEX: { key: string[]; section: string }[] = [];
for (const [section, names] of Object.entries(TABLE)) {
  for (const n of names) INDEX.push({ key: tokens(n), section });
}

export const SECTION_ORDER = Object.keys(TABLE).concat(['Other']);

/** Section for an item name, or 'Other'. Longest keyword match wins. */
export function sectionFor(name: string): string {
  const t = tokens(name);
  if (t.length === 0) return 'Other';
  let best: { section: string; len: number } | null = null;
  for (const entry of INDEX) {
    const k = entry.key;
    // exact phrase containment on token sequence
    for (let i = 0; i + k.length <= t.length; i++) {
      let ok = true;
      for (let j = 0; j < k.length; j++) if (t[i + j] !== k[j]) { ok = false; break; }
      if (ok && (!best || k.length > best.len)) best = { section: entry.section, len: k.length };
    }
  }
  return best ? best.section : 'Other';
}
