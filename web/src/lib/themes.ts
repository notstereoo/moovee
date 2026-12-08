/** Порт CollectionTheme — светлые пары для карточек; текст всегда тёмный (.primary на light). */

export type ThemePair = {
  id: string;
  c1: string;
  c2: string;
  /** Для тени карточки */
  shadow: string;
};

export const collectionThemes: ThemePair[] = [
  { id: "ember", c1: "#FFB39A", c2: "#F2552C", shadow: "#A8153B" },
  { id: "sunset", c1: "#FFC4A8", c2: "#E8436E", shadow: "#E8436E" },
  { id: "coral", c1: "#FFB3B3", c2: "#FF6B6B", shadow: "#C44569" },
  { id: "ocean", c1: "#9AD0F5", c2: "#1E88E5", shadow: "#0B3C8C" },
  { id: "teal", c1: "#8FDDE6", c2: "#19A7B8", shadow: "#1B5E8C" },
  { id: "mint", c1: "#9AF0E4", c2: "#2DD4BF", shadow: "#0F766E" },
  { id: "forest", c1: "#8EE0C4", c2: "#0F9B6C", shadow: "#0B4F4A" },
  { id: "amber", c1: "#FFE08A", c2: "#FBBF24", shadow: "#EA580C" },
  { id: "gold", c1: "#F8D39A", c2: "#F2A33A", shadow: "#B5532A" },
  { id: "fog", c1: "#CBD5E1", c2: "#94A3B8", shadow: "#334155" },
  { id: "midnight", c1: "#A8B4D6", c2: "#3B4B7A", shadow: "#0F172A" },
  { id: "indigo", c1: "#C7C9F8", c2: "#6366F1", shadow: "#312E81" },
  { id: "lagoon", c1: "#A5F0F8", c2: "#22D3EE", shadow: "#2563EB" },
  { id: "slate", c1: "#B8C0D0", c2: "#5C6B84", shadow: "#232B3E" },
  { id: "cherry", c1: "#F8A0B4", c2: "#E11D48", shadow: "#7F1D1D" },
  { id: "peach", c1: "#FDC89A", c2: "#FB923C", shadow: "#BE185D" },
];

export function themeForId(id: string, seed = ""): ThemePair {
  const found = collectionThemes.find((t) => t.id === id);
  if (found) return found;
  const key = id || seed;
  let h = 0;
  for (let i = 0; i < key.length; i++) h = (h * 31 + key.charCodeAt(i)) >>> 0;
  return collectionThemes[h % collectionThemes.length];
}

export function filmsText(n: number): string {
  return n === 1 ? "1 film" : `${n} films`;
}

export function savesText(n: number): string {
  return n === 1 ? "1 save" : `${n} saves`;
}

export function peopleText(n: number): string {
  return n === 1 ? "1 person" : `${n} people`;
}
