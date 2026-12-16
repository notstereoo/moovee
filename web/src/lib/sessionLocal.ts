/** Per-user / session localStorage keys that must not leak across account switches. */

export const USERNAME_KEY = "novistar-username";

/** Safe internal redirect after login (blocks open redirects). */
export function safeNextPath(raw: string | null | undefined, fallback = "/home"): string {
  if (!raw) return fallback;
  const path = raw.trim();
  if (!path.startsWith("/") || path.startsWith("//") || path.includes("://")) return fallback;
  if (path.startsWith("/login") || path.startsWith("/signup")) return fallback;
  return path;
}

/** Clear username cache and guest Discover keys. Per-user keys stay; next login uses its own scope. */
export function clearSessionLocalStorage() {
  if (typeof window === "undefined") return;
  try {
    localStorage.removeItem(USERNAME_KEY);
    localStorage.removeItem("discover.seen.guest");
    localStorage.removeItem("discover.taste.guest");
  } catch {
    /* ignore */
  }
}
