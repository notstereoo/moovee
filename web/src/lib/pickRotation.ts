// Ротация персональных рядов главной — те же правила, что в iOS (Domain/PickRotation.swift).

export type RotationEntry = { points: number; seenAt?: number; openedAt?: number };
export type Rotation = Record<string, RotationEntry>;

const VISIT = 30 * 60 * 1000;
const LIMIT = 3;
const OPEN_POINTS = 2;
const REST = 30 * 86_400_000;

const last = (e: RotationEntry) => Math.max(e.seenAt ?? 0, e.openedAt ?? 0);

function add(rotation: Rotation, id: number, points: number, stamp: "seenAt" | "openedAt", now: number) {
  let entry = rotation[id] ?? { points: 0 };
  if (now - last(entry) >= REST) entry = { points: 0 };
  const previous = entry[stamp];
  if (previous !== undefined && now - previous < VISIT) return;
  rotation[id] = { ...entry, points: entry.points + points, [stamp]: now };
}

export const markSeen = (r: Rotation, id: number, now: number) => add(r, id, 1, "seenAt", now);
export const markOpened = (r: Rotation, id: number, now: number) => add(r, id, OPEN_POINTS, "openedAt", now);

function isResting(r: Rotation, id: number, now: number) {
  const entry = r[id];
  if (!entry || entry.points < LIMIT) return false;
  const age = now - last(entry);
  return age >= VISIT && age < REST;
}

/** Свежие названия в прежнем порядке; отдохнувшие добирают ряд, только если их не хватает. */
export function arrange<T extends { id: number }>(r: Rotation, items: T[], size: number, now: number): T[] {
  const fresh = items.filter((i) => !isResting(r, i.id, now));
  if (fresh.length >= size) return fresh.slice(0, size);
  const resting = items
    .filter((i) => isResting(r, i.id, now))
    .sort((a, b) => last(r[a.id]) - last(r[b.id]));
  return [...fresh, ...resting.slice(0, size - fresh.length)];
}

const key = (userId: string) => `reco.rotation.${userId}`;

export function loadRotation(userId: string): Rotation {
  try {
    const stored = JSON.parse(localStorage.getItem(key(userId)) ?? "{}") as Rotation;
    const now = Date.now();
    return Object.fromEntries(Object.entries(stored).filter(([, e]) => now - last(e) < REST));
  } catch {
    return {};
  }
}

export function saveRotation(userId: string, rotation: Rotation) {
  try {
    localStorage.setItem(key(userId), JSON.stringify(rotation));
  } catch {
    // Хранилище переполнено или запрещено — ряд просто не будет меняться.
  }
}
