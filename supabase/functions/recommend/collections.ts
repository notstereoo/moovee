// Чужие открытые подборки, отсортированные по близости к вкусу.

import type { Details, Mode, TasteProfile } from "./types.ts";
import { titleKey, type TitleRef } from "./types.ts";

export interface PublicCollection {
  id: string;
  likes: number;
  items: TitleRef[];
}

export interface RankedCollection {
  id: string;
  score: number;
  likes: number;
}

const mean = (values: number[]) => (values.length ? values.reduce((a, b) => a + b, 0) / values.length : 0);

/** Насколько одно название в духе пользователя (0…1). */
function affinity(d: Details, profile: TasteProfile): number {
  const genre = mean(d.genres.map((g) => profile.genres[g] ?? 0));
  const people = Math.max(0, ...d.cast.slice(0, 5).map((p) => profile.actors[p.id] ?? 0), ...d.directors.map((p) => profile.directors[p.id] ?? 0));
  const keyword = Math.min(1, d.keywords.reduce((sum, k) => sum + Math.max(0, profile.keywords[k] ?? 0), 0));
  return Math.max(0, 0.55 * genre + 0.3 * people + 0.15 * keyword);
}

export function rankCollections(
  collections: PublicCollection[], profile: TasteProfile, details: Map<string, Details>,
): { mode: Mode; items: RankedCollection[] } {
  // «Моё и похожее на моё»: любимое и то, что каталог советует к нему.
  const close = new Set<string>();
  for (const seed of profile.seeds) {
    close.add(titleKey(seed));
    details.get(titleKey(seed))?.recommendations.forEach((s) => close.add(titleKey(s)));
  }
  const items = collections
    .filter((c) => c.items.length > 0)
    .map((c) => {
      const known = c.items.map((i) => details.get(titleKey(i))).filter((d) => d !== undefined);
      const taste = mean(known.map((d) => affinity(d!, profile)));
      const hits = c.items.filter((i) => close.has(titleKey(i))).length;
      // Корень из размера: длинная свалка не выигрывает одним количеством.
      const overlap = Math.min(1, hits / Math.sqrt(c.items.length * 3));
      const popularity = Math.min(1, Math.log10(1 + c.likes) / 2);
      const personal = 0.55 * taste + 0.45 * overlap;
      return { id: c.id, likes: c.likes, score: Math.round((profile.confidence * personal + 0.08 * popularity) * 10000) / 10000 };
    })
    .sort((a, b) => b.score - a.score || a.id.localeCompare(b.id));
  return { mode: profile.mode, items };
}
