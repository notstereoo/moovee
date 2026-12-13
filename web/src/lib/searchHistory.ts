import type { SupabaseClient } from "@supabase/supabase-js";

/** Как в iOS: `title-603-`, `person-287-`, `user-0-<uuid>`. */
export type RecentSearchKind = "title" | "person" | "user";

export type RecentSearch = {
  id: string;
  kind: RecentSearchKind;
  number: number;
  userID: string | null;
  name: string;
  detail: string | null;
  imagePath: string | null;
  at: string;
};

export const RECENT_SEARCH_LIMIT = 20;

export function recentSearchId(item: {
  kind: RecentSearchKind;
  number: number;
  userID?: string | null;
}): string {
  return `${item.kind}-${item.number}-${item.userID ?? ""}`;
}

export function makeRecentSearch(input: {
  kind: RecentSearchKind;
  number?: number;
  userID?: string | null;
  name: string;
  detail?: string | null;
  imagePath?: string | null;
  at?: string;
}): RecentSearch {
  const number = input.number ?? 0;
  const userID = input.userID ?? null;
  return {
    id: recentSearchId({ kind: input.kind, number, userID }),
    kind: input.kind,
    number,
    userID,
    name: input.name,
    detail: input.detail ?? null,
    imagePath: input.imagePath ?? null,
    at: input.at ?? new Date().toISOString(),
  };
}

type HistoryRow = {
  kind: RecentSearchKind;
  number: number | null;
  ref_user_id: string | null;
  name: string;
  detail: string | null;
  image_path: string | null;
  searched_at: string;
};

function fromRow(row: HistoryRow): RecentSearch {
  return makeRecentSearch({
    kind: row.kind,
    number: row.number ?? 0,
    userID: row.ref_user_id,
    name: row.name,
    detail: row.detail,
    imagePath: row.image_path,
    at: row.searched_at,
  });
}

export function recentSearchStorageKey(userId: string | null): string {
  return userId ? `novistar-recent-searches.${userId}` : "novistar-recent-searches.local";
}

export function readLocalRecentSearches(userId: string | null): RecentSearch[] {
  if (typeof window === "undefined") return [];
  try {
    const raw = localStorage.getItem(recentSearchStorageKey(userId));
    if (!raw) return [];
    const parsed = JSON.parse(raw) as RecentSearch[];
    return Array.isArray(parsed) ? parsed.slice(0, RECENT_SEARCH_LIMIT) : [];
  } catch {
    return [];
  }
}

export function writeLocalRecentSearches(userId: string | null, items: RecentSearch[]) {
  if (typeof window === "undefined") return;
  try {
    localStorage.setItem(
      recentSearchStorageKey(userId),
      JSON.stringify(items.slice(0, RECENT_SEARCH_LIMIT)),
    );
  } catch {
    /* private mode */
  }
}

/** Новее `at` побеждает; порядок — свежие сверху, не больше 20. */
export function mergeRecentSearches(a: RecentSearch[], b: RecentSearch[]): RecentSearch[] {
  const byId = new Map<string, RecentSearch>();
  for (const item of [...a, ...b]) {
    if (!item?.id || !item.kind) continue;
    const prev = byId.get(item.id);
    if (!prev || (item.at ?? "") >= (prev.at ?? "")) byId.set(item.id, item);
  }
  return [...byId.values()]
    .sort((x, y) => (y.at ?? "").localeCompare(x.at ?? ""))
    .slice(0, RECENT_SEARCH_LIMIT);
}

export async function fetchRecentSearches(supabase: SupabaseClient): Promise<RecentSearch[]> {
  const { data, error } = await supabase
    .from("search_history")
    .select("kind, number, ref_user_id, name, detail, image_path, searched_at")
    .order("searched_at", { ascending: false })
    .limit(RECENT_SEARCH_LIMIT);
  if (error) throw error;
  return ((data ?? []) as HistoryRow[]).map(fromRow);
}

export async function upsertRecentSearch(
  supabase: SupabaseClient,
  userId: string,
  item: RecentSearch,
) {
  const row = {
    user_id: userId,
    item_id: item.id || recentSearchId(item),
    kind: item.kind,
    number: item.number,
    ref_user_id: item.userID,
    name: item.name.slice(0, 200),
    detail: item.detail ? item.detail.slice(0, 200) : null,
    image_path: item.imagePath ? item.imagePath.slice(0, 300) : null,
    searched_at: item.at || new Date().toISOString(),
  };
  const { error } = await supabase
    .from("search_history")
    .upsert(row, { onConflict: "user_id,item_id" });
  if (error) throw error;
}

export async function clearRecentSearches(supabase: SupabaseClient, userId: string) {
  const { error } = await supabase.from("search_history").delete().eq("user_id", userId);
  if (error) throw error;
}
