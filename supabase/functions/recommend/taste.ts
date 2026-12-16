// Профиль вкуса. Считается заново из текущих данных пользователя, а не накапливается по событиям:
// повтор действия ничего не меняет, а отмена действия убирает его вклад.

import type { Config, Weights } from "./config.ts";
import type { Details, Mode, TasteProfile, TitleRef, UserData } from "./types.ts";
import { titleKey } from "./types.ts";

export interface Signal extends TitleRef {
  weight: number;
}

/**
 * Один вес на название, сколько бы действий с ним ни было. Отрицательное мнение (плохая оценка,
 * «не интересно») сильнее того, что фильм когда-то сохранили; из положительных берётся самое сильное.
 */
export function titleSignals(user: UserData, weights: Weights): Signal[] {
  const positive = new Map<string, Signal>();
  const negative = new Map<string, Signal>();
  const put = (ref: TitleRef, weight: number) => {
    if (weight === 0) return;
    const bucket = weight > 0 ? positive : negative;
    const key = titleKey(ref);
    const old = bucket.get(key);
    if (!old || Math.abs(weight) > Math.abs(old.weight)) bucket.set(key, { type: ref.type, id: ref.id, weight });
  };
  for (const f of user.favorites) put(f, weights.favoriteTitle);
  for (const s of user.saved) put(s, s.watched ? weights.watched : weights.saved);
  for (const r of user.ratings) put(r, weights.rating[String(r.rating)] ?? 0);
  for (const h of user.hidden) put(h, weights.notInterested);
  for (const key of negative.keys()) positive.delete(key);
  return [...positive.values(), ...negative.values()].sort((a, b) => b.weight - a.weight);
}

/**
 * Всё, что повторно предлагать нельзя: любимое, сохранённое, оценённое и отклонённое за последние
 * `cooldownDays` дней. Позже отклонённое может вернуться, но отрицательный вес у него остаётся.
 */
export function excludedKeys(user: UserData, today = new Date(), cooldownDays = 180): Set<string> {
  const since = today.getTime() - cooldownDays * 86_400_000;
  const hidden = user.hidden.filter((h) => !h.at || Date.parse(h.at) > since);
  return new Set([...user.favorites, ...user.saved, ...user.ratings, ...hidden].map(titleKey));
}

/** Мультфильмы, семейное и детское: предлагаем, только если интерес к ним явно перевешивает отказы. */
const OPT_IN_GENRES = [16, 10751, 10762];

function mutedGenres(signals: Signal[], details: Map<string, Details>): number[] {
  return OPT_IN_GENRES.filter((genre) => {
    let yes = 0;
    let no = 0;
    for (const s of signals) {
      if (!details.get(titleKey(s))?.genres.includes(genre)) continue;
      if (s.weight > 0) yes += s.weight;
      else no -= s.weight;
    }
    return yes < 4 || yes <= no;
  });
}

type Vector = Map<number, number>;

const add = (v: Vector, id: number, amount: number) => v.set(id, (v.get(id) ?? 0) + amount);

/** Доля от всего объёма действий, затем самый сильный признак — 1. Значения в пределах -1…1. */
function normalize(v: Vector, total: number, smoothing: number): Record<string, number> {
  const shares = [...v].map(([id, raw]) => [id, raw / (total + smoothing)] as const);
  const max = Math.max(0, ...shares.map(([, s]) => Math.abs(s)));
  if (max === 0) return {};
  return Object.fromEntries(
    shares
      .map(([id, s]) => [String(id), Math.round((s / max) * 1000) / 1000] as const)
      .filter(([, s]) => s !== 0)
      .sort((a, b) => Math.abs(b[1]) - Math.abs(a[1]))
      .slice(0, 60),
  );
}

export function buildProfile(user: UserData, details: Map<string, Details>, config: Config): TasteProfile {
  const { weights, params } = config;
  const signals = titleSignals(user, weights);
  const genres: Vector = new Map();
  const actors: Vector = new Map();
  const directors: Vector = new Map();
  const keywords: Vector = new Map();
  const names: Record<string, string> = {};
  let titleTotal = 0;

  for (const signal of signals) {
    const d = details.get(titleKey(signal));
    if (!d) continue;
    const w = signal.weight;
    titleTotal += Math.abs(w);
    for (const g of d.genres) add(genres, g, w);
    for (const k of d.keywords) add(keywords, k, w);
    // Главные роли важнее эпизодических.
    d.cast.slice(0, 5).forEach((p, i) => {
      add(actors, p.id, w * (i < 2 ? 1 : 0.6));
      names[`p${p.id}`] = p.name;
    });
    for (const p of d.directors) {
      add(directors, p.id, w);
      names[`p${p.id}`] = p.name;
    }
  }

  // Названные прямо любимые люди — сверх того, что видно по фильмам.
  for (const p of dedupe(user.actors)) {
    add(actors, p.id, weights.favoriteActor);
    names[`p${p.id}`] = p.name;
  }
  for (const p of dedupe(user.directors)) {
    add(directors, p.id, weights.favoriteDirector);
    names[`p${p.id}`] = p.name;
  }

  const peopleTotal = dedupe(user.actors).length * weights.favoriteActor + dedupe(user.directors).length * weights.favoriteDirector;
  const strength = signals.reduce((sum, s) => sum + Math.max(0, s.weight), 0) + peopleTotal;
  const confidence = strength / (strength + params.confidenceHalf);
  const mode: Mode = strength <= 0 ? "popular" : strength < params.personalStrength ? "blend" : "personal";

  const seeds = signals
    .filter((s) => s.weight > 0 && details.has(titleKey(s)))
    .map((s) => ({ type: s.type, id: s.id, weight: s.weight, title: details.get(titleKey(s))!.title }));

  return {
    genres: normalize(genres, titleTotal, params.smoothing),
    actors: normalize(actors, titleTotal + peopleTotal, params.smoothing),
    directors: normalize(directors, titleTotal + peopleTotal, params.smoothing),
    keywords: normalize(keywords, titleTotal, params.smoothing),
    names,
    seeds,
    strength,
    confidence: Math.round(confidence * 1000) / 1000,
    mode,
    muted: mutedGenres(signals, details),
  };
}

export function dedupe<T extends { id: number }>(list: T[]): T[] {
  return [...new Map(list.map((x) => [x.id, x])).values()];
}
