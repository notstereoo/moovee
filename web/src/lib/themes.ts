/** Порт CollectionTheme.swift: 32 пресета + custom + light/dark HSB-формулы. */

export type ThemeBase = {
  id: string;
  name: string;
  baseTop: number;
  baseBottom: number;
};

export type ThemePair = {
  id: string;
  name: string;
  /** Adaptive top (light mode default for SSR / inline) */
  c1: string;
  /** Adaptive bottom */
  c2: string;
  shadow: string;
  lightTop: string;
  lightBottom: string;
  darkTop: string;
  darkBottom: string;
};

const CUSTOM_PREFIX = "custom:";

const PRESETS: ThemeBase[] = [
  { id: "ember", name: "Ember", baseTop: 0xf2552c, baseBottom: 0xa8153b },
  { id: "sunset", name: "Sunset", baseTop: 0xff8a5b, baseBottom: 0xe8436e },
  { id: "coral", name: "Coral", baseTop: 0xff6b6b, baseBottom: 0xc44569 },
  { id: "cherry", name: "Cherry", baseTop: 0xe11d48, baseBottom: 0x7f1d1d },
  { id: "crimson", name: "Crimson", baseTop: 0xd7263d, baseBottom: 0x5b0e2d },
  { id: "rose", name: "Rose", baseTop: 0xe8436e, baseBottom: 0x7b2cbf },
  { id: "magenta", name: "Magenta", baseTop: 0xd946ef, baseBottom: 0x6d28d9 },
  { id: "plum", name: "Plum", baseTop: 0xa93e9b, baseBottom: 0x3d1f6e },
  { id: "violet", name: "Violet", baseTop: 0x8e54e9, baseBottom: 0x4776e6 },
  { id: "indigo", name: "Indigo", baseTop: 0x6366f1, baseBottom: 0x312e81 },
  { id: "ocean", name: "Ocean", baseTop: 0x1e88e5, baseBottom: 0x0b3c8c },
  { id: "sky", name: "Sky", baseTop: 0x4fb5e8, baseBottom: 0x6c63d9 },
  { id: "lagoon", name: "Lagoon", baseTop: 0x22d3ee, baseBottom: 0x2563eb },
  { id: "teal", name: "Teal", baseTop: 0x19a7b8, baseBottom: 0x1b5e8c },
  { id: "mint", name: "Mint", baseTop: 0x2dd4bf, baseBottom: 0x0f766e },
  { id: "forest", name: "Forest", baseTop: 0x0f9b6c, baseBottom: 0x0b4f4a },
  { id: "lime", name: "Lime", baseTop: 0x84cc16, baseBottom: 0x15803d },
  { id: "amber", name: "Amber", baseTop: 0xfbbf24, baseBottom: 0xea580c },
  { id: "gold", name: "Gold", baseTop: 0xf2a33a, baseBottom: 0xb5532a },
  { id: "peach", name: "Peach", baseTop: 0xfb923c, baseBottom: 0xbe185d },
  { id: "lavender", name: "Lavender", baseTop: 0x9a8fbf, baseBottom: 0x3b3566 },
  { id: "dustyrose", name: "Dusty rose", baseTop: 0xb07a8a, baseBottom: 0x4a2c3a },
  { id: "clay", name: "Clay", baseTop: 0xb08968, baseBottom: 0x5c4033 },
  { id: "sage", name: "Sage", baseTop: 0x6b8f71, baseBottom: 0x2f4f4f },
  { id: "moss", name: "Moss", baseTop: 0x6b7f3a, baseBottom: 0x2b3a1d },
  { id: "fog", name: "Fog", baseTop: 0x94a3b8, baseBottom: 0x334155 },
  { id: "midnight", name: "Midnight", baseTop: 0x3b4b7a, baseBottom: 0x0f172a },
  { id: "ink", name: "Ink", baseTop: 0x334155, baseBottom: 0x020617 },
  { id: "stone", name: "Stone", baseTop: 0x78716c, baseBottom: 0x292524 },
  { id: "ash", name: "Ash", baseTop: 0x8e8e93, baseBottom: 0x2c2c2e },
  { id: "slate", name: "Slate", baseTop: 0x5c6b84, baseBottom: 0x232b3e },
  { id: "graphite", name: "Graphite", baseTop: 0x3a3a3c, baseBottom: 0x111114 },
];

function hexToRgb(hex: number): [number, number, number] {
  return [(hex >> 16) & 0xff, (hex >> 8) & 0xff, hex & 0xff];
}

function rgbToHex(r: number, g: number, b: number): string {
  const byte = (x: number) =>
    Math.round(Math.min(1, Math.max(0, x)) * 255)
      .toString(16)
      .padStart(2, "0");
  return `#${byte(r)}${byte(g)}${byte(b)}`.toUpperCase();
}

/** RGB 0–1 → HSB (hue 0–1). */
function rgbToHsb(r: number, g: number, b: number): [number, number, number] {
  const max = Math.max(r, g, b);
  const min = Math.min(r, g, b);
  const d = max - min;
  let h = 0;
  if (d !== 0) {
    if (max === r) h = ((g - b) / d + (g < b ? 6 : 0)) / 6;
    else if (max === g) h = ((b - r) / d + 2) / 6;
    else h = ((r - g) / d + 4) / 6;
  }
  const s = max === 0 ? 0 : d / max;
  return [h, s, max];
}

function hsbToRgb(h: number, s: number, v: number): [number, number, number] {
  const i = Math.floor(h * 6);
  const f = h * 6 - i;
  const p = v * (1 - s);
  const q = v * (1 - f * s);
  const t = v * (1 - (1 - f) * s);
  switch (i % 6) {
    case 0:
      return [v, t, p];
    case 1:
      return [q, v, p];
    case 2:
      return [p, v, t];
    case 3:
      return [p, q, v];
    case 4:
      return [t, p, v];
    default:
      return [v, p, q];
  }
}

function hsbOfHex(hex: number): [number, number, number] {
  const [r, g, b] = hexToRgb(hex);
  return rgbToHsb(r / 255, g / 255, b / 255);
}

/** Светлая тема: тот же hue, светлый и яркий. */
function lightHex(hex: number, bright: number, saturation: number): string {
  const [h, s] = hsbOfHex(hex);
  const [r, g, b] = hsbToRgb(h, Math.min(1, s * saturation + 0.02), bright);
  return rgbToHex(r, g, b);
}

/** Тёмная тема: глубже; brightness capped. */
function darkHex(hex: number, maxBrightness: number): string {
  const [h, s, br] = hsbOfHex(hex);
  const [r, g, b] = hsbToRgb(h, s * 0.85, Math.min(br, maxBrightness));
  return rgbToHex(r, g, b);
}

function toPair(base: ThemeBase): ThemePair {
  const lightTop = lightHex(base.baseTop, 0.97, 0.5);
  const lightBottom = lightHex(base.baseBottom, 0.86, 0.78);
  const darkTop = darkHex(base.baseTop, 0.46);
  const darkBottom = darkHex(base.baseBottom, 0.26);
  return {
    id: base.id,
    name: base.name,
    c1: lightTop,
    c2: lightBottom,
    shadow: `#${base.baseBottom.toString(16).padStart(6, "0").toUpperCase()}`,
    lightTop,
    lightBottom,
    darkTop,
    darkBottom,
  };
}

function fromBases(top: number, bottom: number, id: string, name: string): ThemePair {
  return toPair({ id, name, baseTop: top, baseBottom: bottom });
}

export const collectionThemes: ThemePair[] = PRESETS.map(toPair);

export function parseCustom(code: string): { top: number; bottom: number } | null {
  const body = code.startsWith(CUSTOM_PREFIX) ? code.slice(CUSTOM_PREFIX.length) : code;
  const parts = body.split("-");
  if (parts.length !== 2 || parts[0].length !== 6 || parts[1].length !== 6) return null;
  const top = Number.parseInt(parts[0], 16);
  const bottom = Number.parseInt(parts[1], 16);
  if (Number.isNaN(top) || Number.isNaN(bottom)) return null;
  return { top, bottom };
}

export function customThemeCode(top: number, bottom: number): string {
  const hex = (n: number) => (n & 0xffffff).toString(16).padStart(6, "0").toUpperCase();
  return `${CUSTOM_PREFIX}${hex(top)}-${hex(bottom)}`;
}

export function isCustomTheme(id: string): boolean {
  return id.startsWith(CUSTOM_PREFIX);
}

function hashSeed(key: string): number {
  let h = 0;
  for (let i = 0; i < key.length; i++) h = (h * 31 + key.charCodeAt(i)) >>> 0;
  return h;
}

export function themeForId(id: string, seed = ""): ThemePair {
  if (id) {
    const custom = parseCustom(id);
    if (custom) {
      return fromBases(custom.top, custom.bottom, id, "Custom");
    }
    const found = collectionThemes.find((t) => t.id === id);
    if (found) return found;
  }
  const key = id || seed;
  const idx = hashSeed(key) % collectionThemes.length;
  return collectionThemes[idx];
}

/** CSS variables for adaptive showcase / detail gradients.
 *  Не задаём --c1/--c2 напрямую: .showcase / .collection-detail
 *  сами берут light/dark через [data-theme].
 */
export function themeCssVars(theme: ThemePair): Record<string, string> {
  return {
    "--c1-light": theme.lightTop,
    "--c2-light": theme.lightBottom,
    "--c1-dark": theme.darkTop,
    "--c2-dark": theme.darkBottom,
    "--theme-shadow": theme.shadow,
  };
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
