/** Эмодзи-наборы для клика по лого: кино + жанры + трендовые вайбы. */

export const CINEMA_EMOJIS = ["🎬", "🍿", "🎥", "🎞️", "📽️", "🎟️", "🏆", "⭐", "🎭", "🪑"] as const;

const GENRE_PACKS: { id: string; match: RegExp; emojis: string[] }[] = [
  { id: "action", match: /\b(action|mission|john wick|mad max|fast|furious|bond|bourne)\b/i, emojis: ["💥", "🔥", "🦸", "⚔️", "🏎️"] },
  { id: "horror", match: /\b(horror|scream|conjuring|exorcist|nosferatu|halloween|it\b|alien)\b/i, emojis: ["👻", "🎃", "💀", "🦇", "🩸"] },
  { id: "romance", match: /\b(romance|love|romantic|before sunrise|la la land|notebook|pride)\b/i, emojis: ["💕", "💋", "🌹", "💌", "🥰"] },
  { id: "scifi", match: /\b(sci-?fi|science fiction|blade runner|matrix|interstellar|arrival|alien|dune)\b/i, emojis: ["🚀", "👽", "🛸", "🤖", "🌌"] },
  { id: "comedy", match: /\b(comedy|funny|hangover|superbad|barbie|deadpool)\b/i, emojis: ["😂", "🤣", "🎉", "🤪", "🥳"] },
  { id: "animation", match: /\b(animation|animated|pixar|ghibli|spider-verse|toy story|inside out|moana)\b/i, emojis: ["✨", "🎨", "🦄", "🌈", "🐰"] },
  { id: "fantasy", match: /\b(fantasy|lord of the rings|hobbit|harry potter|wicked|narnia|dragon)\b/i, emojis: ["🧙", "🐉", "🗡️", "🏰", "✨"] },
  { id: "thriller", match: /\b(thriller|gone girl|se7en|zodiac|prisoners|fight club)\b/i, emojis: ["🔪", "🕵️", "😱", "🌑", "⚡"] },
  { id: "drama", match: /\b(drama|oppenheimer|shawshank|godfather|parasite|whiplash)\b/i, emojis: ["🎭", "😢", "💔", "🌧️", "🎼"] },
  { id: "crime", match: /\b(crime|mafia|godfather|goodfellas|pulp fiction|joker)\b/i, emojis: ["🔫", "🃏", "🕶️", "💼", "🌃"] },
  { id: "war", match: /\b(war|dunkirk|1917|saving private|band of brothers)\b/i, emojis: ["🪖", "✈️", "💣", "🎖️", "📜"] },
  { id: "music", match: /\b(musical|music|whiplash|la la land|tick.?tick|wicked|bohemian)\b/i, emojis: ["🎵", "🎤", "🎹", "🥁", "🌟"] },
];

/** Трендовые/хайповые фильмы — обновлять по сезону. */
const TREND_VIBES: { keys: RegExp; emojis: string[] }[] = [
  { keys: /\b(dune|arrakis|fremen|part two|messiah)\b/i, emojis: ["🏜️", "🪱", "👁️", "⚔️", "💠"] },
  { keys: /\b(wicked|glinda|elphaba|oz)\b/i, emojis: ["🧙‍♀️", "💚", "🧹", "🩷", "✨"] },
  { keys: /\b(deadpool|wolverine|marvel|avengers|spider)\b/i, emojis: ["🦸", "💀", "😹", "⚡", "🥊"] },
  { keys: /\b(barbie|ken)\b/i, emojis: ["💅", "🩷", "👠", "🚗", "🪩"] },
  { keys: /\b(oppenheimer|atomic|nolan)\b/i, emojis: ["⚛️", "🎩", "☢️", "🧪", "⏳"] },
  { keys: /\b(godzilla|kong|monsterverse)\b/i, emojis: ["🦖", "🦍", "🏙️", "💥", "🌊"] },
  { keys: /\b(joker|folie|harley)\b/i, emojis: ["🃏", "🤡", "💜", "🎭", "💄"] },
  { keys: /\b(gladiator|rome|maximus)\b/i, emojis: ["🏛️", "⚔️", "🦁", "🛡️", "🏟️"] },
  { keys: /\b(minecraft|steve)\b/i, emojis: ["🟩", "⛏️", "🐷", "🧱", "💎"] },
  { keys: /\b(superman|batman|dc)\b/i, emojis: ["🦸‍♂️", "🦇", "💙", "🛡️", "🌆"] },
  { keys: /\b(sinners|vampire)\b/i, emojis: ["🧛", "🩸", "🌙", "🎸", "🔥"] },
  { keys: /\b(avatar|pandora|na'?vi)\b/i, emojis: ["🌀", "🌿", "🔵", "🐉", "🌏"] },
];

/** Ротация «что сейчас в тренде», если у пользователя нет своих сигналов. */
const WEEKLY_TREND_PACKS: string[][] = [
  ["🏜️", "🪱", "👁️", "💠", "⚔️"], // Dune vibe
  ["🧙‍♀️", "💚", "🧹", "🩷", "✨"], // Wicked
  ["🦸", "💀", "⚡", "🥊", "😹"], // comic / Deadpool
  ["🧛", "🩸", "🌙", "🎸", "🔥"], // Sinners-ish
  ["🏛️", "⚔️", "🦁", "🛡️", "🏟️"], // Gladiator
  ["🦖", "🦍", "🏙️", "💥", "🌊"], // monsters
  ["🦸‍♂️", "🦇", "💙", "🌆", "⚡"], // DC
  ["🟩", "⛏️", "🐷", "💎", "🧱"], // Minecraft
];

const FAVORITES_TITLES_KEY = "novistar-fav-titles";

export function readCachedFavoriteTitles(): string[] {
  try {
    const raw = localStorage.getItem(FAVORITES_TITLES_KEY);
    if (!raw) return [];
    const parsed = JSON.parse(raw) as unknown;
    return Array.isArray(parsed) ? parsed.filter((t): t is string => typeof t === "string") : [];
  } catch {
    return [];
  }
}

export function cacheFavoriteTitles(titles: string[]) {
  try {
    localStorage.setItem(FAVORITES_TITLES_KEY, JSON.stringify(titles.slice(0, 40)));
  } catch {
    /* ignore */
  }
}

/** Добавляет/убирает тайтл (и жанры) в кэш для персонального burst. */
export function rememberFavoriteForBurst(
  title: string,
  genres: { name: string }[] | null | undefined,
  liked: boolean,
) {
  const signal = [title, ...(genres?.map((g) => g.name) ?? [])].filter(Boolean).join(" ");
  if (!signal) return;
  const current = readCachedFavoriteTitles().filter((t) => !t.startsWith(`${title} `) && t !== title);
  if (liked) current.unshift(signal);
  cacheFavoriteTitles(current);
}

function weekIndex(): number {
  const now = new Date();
  const start = new Date(Date.UTC(now.getUTCFullYear(), 0, 1));
  const day = Math.floor((now.getTime() - start.getTime()) / 86_400_000);
  return Math.floor((day + start.getUTCDay()) / 7);
}

function pickN<T>(pool: T[], n: number): T[] {
  const copy = [...pool];
  for (let i = copy.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [copy[i], copy[j]] = [copy[j], copy[i]];
  }
  return copy.slice(0, Math.min(n, copy.length));
}

function packsForTitles(titles: string[]): string[] {
  const blob = titles.join(" · ");
  const out: string[] = [];
  for (const pack of GENRE_PACKS) {
    if (pack.match.test(blob) || titles.some((t) => pack.match.test(t))) {
      out.push(...pack.emojis);
    }
  }
  for (const vibe of TREND_VIBES) {
    if (vibe.keys.test(blob) || titles.some((t) => vibe.keys.test(t))) {
      out.push(...vibe.emojis);
    }
  }
  return out;
}

/** Собирает пул эмодзи под клик: база + жанры из избранного + тренды недели. */
export function buildLogoBurstPool(favoriteTitles: string[] = []): string[] {
  const personal = packsForTitles(favoriteTitles);
  const weekly = WEEKLY_TREND_PACKS[weekIndex() % WEEKLY_TREND_PACKS.length] ?? WEEKLY_TREND_PACKS[0];
  const pool = [...CINEMA_EMOJIS, ...weekly, ...personal];
  // чуть больше веса личным/трендовым
  if (personal.length) pool.push(...pickN(personal, Math.min(6, personal.length)));
  pool.push(...pickN(weekly, 4));
  return pool;
}

export function pickBurstEmojis(count = 18, favoriteTitles: string[] = []): string[] {
  const pool = buildLogoBurstPool(favoriteTitles);
  const result: string[] = [];
  for (let i = 0; i < count; i++) {
    result.push(pool[Math.floor(Math.random() * pool.length)]!);
  }
  return result;
}
