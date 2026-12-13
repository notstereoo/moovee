import type { SupabaseClient } from "@supabase/supabase-js";
import { appMediaId, mediaParts, yearOf } from "./media";
import type { Collection, CollectionItem, Movie } from "./types";

/** Название для экрана. У системной «Saved» в базе может лежать старое «Watch later». */
export function collectionTitle(c: Pick<Collection, "title" | "is_watch_later">): string {
  return c.is_watch_later ? "Saved" : c.title;
}

export function itemMovie(item: CollectionItem): Movie {
  const id = appMediaId(item.media_type, item.tmdb_id);
  return {
    id,
    title: item.media?.title ?? `Title ${item.tmdb_id}`,
    overview: null,
    posterPath: item.media?.poster_path ?? null,
    backdropPath: null,
    releaseDate: item.media?.year ?? null,
    voteAverage: null,
    runtime: null,
    genres: null,
  };
}

export async function ensureSystemCollections(
  supabase: SupabaseClient,
  userId: string,
): Promise<void> {
  const { data, error } = await supabase
    .from("collections")
    .select("id, is_watch_later, is_watched")
    .eq("owner_id", userId);
  // Без этого ошибка чтения выглядела бы как «списков нет» и создала бы второй «Saved».
  if (error) throw error;

  const rows = data ?? [];
  if (!rows.some((c) => c.is_watch_later)) {
    await supabase.from("collections").insert({
      id: crypto.randomUUID(),
      owner_id: userId,
      title: "Saved",
      details: "",
      is_public: false,
      is_watch_later: true,
      is_watched: false,
    });
  }
  if (!rows.some((c) => c.is_watched)) {
    await supabase.from("collections").insert({
      id: crypto.randomUUID(),
      owner_id: userId,
      title: "Watched",
      details: "",
      is_public: false,
      is_watch_later: false,
      is_watched: true,
    });
  }
}

export async function listMyCollections(
  supabase: SupabaseClient,
  userId: string,
): Promise<Collection[]> {
  const { data, error } = await supabase
    .from("collections")
    .select("*")
    .eq("owner_id", userId)
    .order("created_at", { ascending: false });
  if (error) throw error;
  return (data ?? []) as Collection[];
}

export type CollectionCardStats = {
  count: number;
  saves: number;
  posters: (string | null)[];
};

/** Постеры + число фильмов/сейвов для карточек коллекций (2 запроса вместо 2N). */
export async function collectionCardStats(
  supabase: SupabaseClient,
  collections: Collection[],
): Promise<Record<string, CollectionCardStats>> {
  const out: Record<string, CollectionCardStats> = {};
  if (!collections.length) return out;

  for (const c of collections) {
    out[c.id] = {
      count: 0,
      saves: 0,
      posters: c.cover_poster_path ? [c.cover_poster_path] : [],
    };
  }

  const ids = collections.map((c) => c.id);

  const [itemsRes, savesRes] = await Promise.all([
    supabase
      .from("collection_items")
      .select("collection_id, position, media(poster_path)")
      .in("collection_id", ids)
      .order("position", { ascending: true }),
    supabase.from("saved_collections").select("collection_id").in("collection_id", ids),
  ]);

  const saveCounts = new Map<string, number>();
  for (const row of savesRes.data ?? []) {
    const id = row.collection_id as string;
    saveCounts.set(id, (saveCounts.get(id) ?? 0) + 1);
  }

  const postersById = new Map<string, string[]>();
  const countById = new Map<string, number>();

  for (const row of itemsRes.data ?? []) {
    const id = row.collection_id as string;
    countById.set(id, (countById.get(id) ?? 0) + 1);
    const mediaRaw = row.media as { poster_path?: string | null } | { poster_path?: string | null }[] | null;
    const media = Array.isArray(mediaRaw) ? mediaRaw[0] ?? null : mediaRaw;
    const path = media?.poster_path ?? null;
    if (!path) continue;
    const list = postersById.get(id) ?? [];
    if (list.length < 5 && !list.includes(path)) list.push(path);
    postersById.set(id, list);
  }

  for (const c of collections) {
    const itemPosters = postersById.get(c.id) ?? [];
    const posters = [
      c.cover_poster_path,
      ...itemPosters.filter((p) => p !== c.cover_poster_path),
    ]
      .filter((p): p is string => Boolean(p))
      .slice(0, 5);
    out[c.id] = {
      count: countById.get(c.id) ?? 0,
      saves: saveCounts.get(c.id) ?? 0,
      posters: posters.length > 0 ? posters : [c.cover_poster_path],
    };
  }

  return out;
}

function ilikeTerm(raw: string): string | null {
  const q = raw.trim().replace(/^[@#]+/, "").replace(/[%_\\,()*"]/g, "").trim();
  return q ? `%${q}%` : null;
}

/** Открытые подборки по названию. Системные (saved / watched) не входят. */
export async function searchPublicCollections(
  supabase: SupabaseClient,
  query: string,
  limit = 24,
): Promise<Collection[]> {
  const pattern = ilikeTerm(query);
  if (!pattern) return [];
  const { data, error } = await supabase
    .from("collections")
    .select("*")
    .eq("is_public", true)
    .eq("is_watch_later", false)
    .eq("is_watched", false)
    .ilike("title", pattern)
    .order("created_at", { ascending: false })
    .limit(limit);
  if (error) throw error;
  return (data ?? []) as Collection[];
}

export async function getCollection(
  supabase: SupabaseClient,
  id: string,
): Promise<Collection | null> {
  const { data, error } = await supabase.from("collections").select("*").eq("id", id).maybeSingle();
  if (error) throw error;
  return data as Collection | null;
}

type MediaEmbed = {
  title: string;
  year: string | null;
  poster_path: string | null;
};

function normalizeMediaEmbed(
  raw: MediaEmbed | MediaEmbed[] | null | undefined,
): MediaEmbed | null {
  if (!raw) return null;
  return Array.isArray(raw) ? (raw[0] ?? null) : raw;
}

export async function getCollectionItems(
  supabase: SupabaseClient,
  collectionId: string,
): Promise<CollectionItem[]> {
  const { data, error } = await supabase
    .from("collection_items")
    .select("*, media(title, year, poster_path)")
    .eq("collection_id", collectionId)
    .order("position", { ascending: true });
  if (error) throw error;
  return (data ?? []).map((row) => ({
    ...(row as CollectionItem),
    media: normalizeMediaEmbed(
      row.media as MediaEmbed | MediaEmbed[] | null | undefined,
    ),
  }));
}

export async function upsertMedia(supabase: SupabaseClient, movie: Movie) {
  const { mediaType, tmdbId } = mediaParts(movie.id);
  const row = {
    media_type: mediaType,
    tmdb_id: tmdbId,
    title: movie.title,
    year: yearOf(movie),
    poster_path: movie.posterPath,
    backdrop_path: movie.backdropPath,
    runtime: movie.runtime,
    genres: movie.genres?.map((g) => g.name).join("|") ?? "",
    updated_at: new Date().toISOString(),
  };

  // insert-or-ignore: раньше UPDATE по media был запрещён RLS.
  const { error: insertError } = await supabase
    .from("media")
    .upsert(row, { onConflict: "media_type,tmdb_id", ignoreDuplicates: true });
  if (insertError) throw insertError;

  // Добиваем пустой постер / метаданные, если политика update уже есть.
  if (movie.posterPath) {
    await supabase
      .from("media")
      .update({
        poster_path: movie.posterPath,
        backdrop_path: movie.backdropPath,
        title: movie.title,
        year: yearOf(movie),
        runtime: movie.runtime,
        genres: row.genres,
        updated_at: row.updated_at,
      })
      .eq("media_type", mediaType)
      .eq("tmdb_id", tmdbId)
      .is("poster_path", null);
  }
}

export async function savedCollectionId(
  supabase: SupabaseClient,
  userId: string,
): Promise<string> {
  await ensureSystemCollections(supabase, userId);
  const { data, error } = await supabase
    .from("collections")
    .select("id")
    .eq("owner_id", userId)
    .eq("is_watch_later", true)
    .order("created_at", { ascending: true })
    .limit(1);
  if (error) throw error;
  const id = data?.[0]?.id as string | undefined;
  if (!id) throw new Error("Saved list missing");
  return id;
}

async function collectionFlags(supabase: SupabaseClient, collectionId: string) {
  const { data, error } = await supabase
    .from("collections")
    .select("owner_id, is_watch_later, is_watched")
    .eq("id", collectionId)
    .single();
  if (error) throw error;
  return data as Pick<Collection, "owner_id" | "is_watch_later" | "is_watched">;
}

async function insertItem(supabase: SupabaseClient, collectionId: string, movie: Movie) {
  const { mediaType, tmdbId } = mediaParts(movie.id);

  const { data: existing } = await supabase
    .from("collection_items")
    .select("id")
    .eq("collection_id", collectionId)
    .eq("media_type", mediaType)
    .eq("tmdb_id", tmdbId)
    .maybeSingle();
  if (existing) return;

  const { count } = await supabase
    .from("collection_items")
    .select("*", { count: "exact", head: true })
    .eq("collection_id", collectionId);

  const { error } = await supabase.from("collection_items").insert({
    id: crypto.randomUUID(),
    collection_id: collectionId,
    media_type: mediaType,
    tmdb_id: tmdbId,
    position: count ?? 0,
  });
  if (error) throw error;

  // Обложка коллекции — первый постер, если ещё пусто.
  if (movie.posterPath) {
    await supabase
      .from("collections")
      .update({ cover_poster_path: movie.posterPath })
      .eq("id", collectionId)
      .is("cover_poster_path", null);
  }
}

/** Всё, что лежит в своих подборках, есть и в «Saved». «Watched» — отдельный список. */
export async function addMovieToCollection(
  supabase: SupabaseClient,
  collectionId: string,
  movie: Movie,
) {
  await upsertMedia(supabase, movie);
  const target = await collectionFlags(supabase, collectionId);
  await insertItem(supabase, collectionId, movie);
  if (target.is_watch_later || target.is_watched) return;
  await insertItem(supabase, await savedCollectionId(supabase, target.owner_id), movie);
}

/** Удаление из «Saved» убирает фильм и из всех своих подборок. */
export async function removeMovieFromCollection(
  supabase: SupabaseClient,
  collectionId: string,
  movie: Movie,
) {
  const { mediaType, tmdbId } = mediaParts(movie.id);
  const target = await collectionFlags(supabase, collectionId);
  const remove = async (ids: string[]) => {
    const { error } = await supabase
      .from("collection_items")
      .delete()
      .in("collection_id", ids)
      .eq("media_type", mediaType)
      .eq("tmdb_id", tmdbId);
    if (error) throw error;
  };

  if (target.is_watch_later) {
    // Сначала из подборок: при сбое на полпути «Saved» остаётся надмножеством.
    const others = await ownCollectionIds(supabase, target.owner_id);
    const rest = others.filter((id) => id !== collectionId);
    if (rest.length > 0) await remove(rest);
  } else if (!target.is_watched) {
    // Из «Saved» фильм не пропадает, даже если был добавлен в подборку ещё до этого правила.
    await insertItem(supabase, await savedCollectionId(supabase, target.owner_id), movie);
  }
  await remove([collectionId]);
}

/** Свои списки, кроме «Watched»: именно они делают фильм «сохранённым». */
async function ownCollectionIds(supabase: SupabaseClient, userId: string): Promise<string[]> {
  const { data, error } = await supabase
    .from("collections")
    .select("id")
    .eq("owner_id", userId)
    .eq("is_watched", false);
  if (error) throw error;
  return (data ?? []).map((c) => c.id as string);
}

type ItemRef = Pick<CollectionItem, "collection_id" | "media_type" | "tmdb_id" | "position"> & {
  added_at: string;
};

/** Все записи из списков, старые сначала (PostgREST отдаёт не больше 1000 строк за раз). */
async function itemRefs(supabase: SupabaseClient, collectionIds: string[]): Promise<ItemRef[]> {
  const out: ItemRef[] = [];
  if (collectionIds.length === 0) return out;
  const page = 1000;
  for (let from = 0; ; from += page) {
    const { data, error } = await supabase
      .from("collection_items")
      .select("collection_id, media_type, tmdb_id, added_at, position")
      .in("collection_id", collectionIds)
      .order("added_at", { ascending: true })
      .order("id", { ascending: true })
      .range(from, from + page - 1);
    if (error) throw error;
    out.push(...((data ?? []) as ItemRef[]));
    if (!data || data.length < page) return out;
  }
}

/** id фильмов (сериалы отрицательные), сохранённых пользователем. */
export async function savedMovieIds(
  supabase: SupabaseClient,
  userId: string,
): Promise<Set<number>> {
  const refs = await itemRefs(supabase, await ownCollectionIds(supabase, userId));
  return new Set(refs.map((r) => appMediaId(r.media_type, r.tmdb_id)));
}

/** Дописывает в «Saved» фильмы из своих подборок, сохранённые до появления этого правила. */
export async function backfillSaved(supabase: SupabaseClient, userId: string): Promise<void> {
  const savedId = await savedCollectionId(supabase, userId);
  const refs = await itemRefs(supabase, await ownCollectionIds(supabase, userId));
  const saved = refs.filter((r) => r.collection_id === savedId);
  const have = new Set(saved.map((r) => appMediaId(r.media_type, r.tmdb_id)));
  let position = saved.reduce((max, r) => Math.max(max, r.position), -1);
  const missing = refs.flatMap((r) => {
    const id = appMediaId(r.media_type, r.tmdb_id);
    if (have.has(id)) return [];
    have.add(id);
    position += 1;
    return {
      id: crypto.randomUUID(),
      collection_id: savedId,
      media_type: r.media_type,
      tmdb_id: r.tmdb_id,
      added_at: r.added_at,
      position,
    };
  });
  if (missing.length === 0) return;
  const { error } = await supabase.from("collection_items").insert(missing);
  if (error) throw error;
}

export async function collectionIdsContainingMovie(
  supabase: SupabaseClient,
  userId: string,
  movie: Movie,
): Promise<Set<string>> {
  const { mediaType, tmdbId } = mediaParts(movie.id);
  const { data: mine } = await supabase
    .from("collections")
    .select("id")
    .eq("owner_id", userId);
  const ids = (mine ?? []).map((c) => c.id as string);
  if (ids.length === 0) return new Set();

  const { data, error } = await supabase
    .from("collection_items")
    .select("collection_id")
    .eq("media_type", mediaType)
    .eq("tmdb_id", tmdbId)
    .in("collection_id", ids);
  if (error) throw error;
  return new Set((data ?? []).map((r) => r.collection_id as string));
}

export async function createCollection(
  supabase: SupabaseClient,
  userId: string,
  input: { title: string; details?: string; isPublic?: boolean },
): Promise<Collection> {
  const row = {
    id: crypto.randomUUID(),
    owner_id: userId,
    title: input.title.trim(),
    details: input.details?.trim() ?? "",
    is_public: input.isPublic ?? true,
    is_watch_later: false,
    is_watched: false,
  };
  const { data, error } = await supabase.from("collections").insert(row).select().single();
  if (error) throw error;
  return data as Collection;
}
