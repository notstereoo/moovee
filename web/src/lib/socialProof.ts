import type { SupabaseClient } from "@supabase/supabase-js";
import { mediaParts } from "./media";

/** Что человек, на которого я подписан, сделал с тайтлом (функция `title_social_proof`). */
export type ProofPerson = {
  user_id: string;
  username: string;
  name: string;
  avatar_path: string | null;
  rating: number | null;
  review: string | null;
  has_spoilers: boolean;
  favorite: boolean;
  watched: boolean;
  saved: boolean;
  lists: string[];
  last_at: string | null;
};

function strength(person: ProofPerson): number {
  if (person.favorite) return 5;
  if (person.review) return 4;
  if (person.rating != null) return 3;
  return person.watched ? 2 : 1;
}

export async function titleSocialProof(supabase: SupabaseClient, movieId: number): Promise<ProofPerson[]> {
  const { mediaType, tmdbId } = mediaParts(movieId);
  const { data, error } = await supabase.rpc("title_social_proof", { p_type: mediaType, p_id: tmdbId });
  if (error) throw error;
  type Row = Omit<ProofPerson, "name"> & { display_name: string };
  return ((data ?? []) as Row[])
    .map(({ display_name, ...row }) => ({ ...row, name: display_name || row.username }))
    .sort((a, b) => strength(b) - strength(a) || (b.last_at ?? "").localeCompare(a.last_at ?? ""));
}

/** Те же тексты, что в приложении (`ProofSummary`). */
export function proofSummary(people: ProofPerson[]): { title: string; detail: string | null } | null {
  const lead = people[0];
  if (!lead) return null;
  const name = lead.name;
  const favorites = people.filter((p) => p.favorite).length;
  const watched = people.filter((p) => p.watched || p.rating != null || p.favorite).length;
  const reviews = people.filter((p) => p.review).length;
  const wanting = people.filter((p) => p.saved && !p.watched && p.rating == null && !p.favorite).length;

  let title: string;
  if (lead.favorite) {
    title = favorites === 1 ? `${name}’s favorite` : `Favorite of ${name} +${favorites - 1}`;
  } else if (lead.review) {
    title = lead.rating != null ? `${name} reviewed it · ★ ${lead.rating}` : `${name} reviewed it`;
  } else if (lead.rating != null) {
    title = `${name} rated it ${lead.rating}`;
  } else if (lead.watched) {
    title = watched === 1 ? `${name} watched it` : `${watched} people you follow watched it`;
  } else {
    title = wanting === 1 ? `${name} wants to watch it` : `${wanting} people you follow want to watch`;
  }

  if (people.length === 1) return { title, detail: null };
  const top = strength(lead);
  const parts: string[] = [];
  if (watched > 0 && top !== 2) parts.push(`${watched} watched`);
  if (reviews > 0 && !(top === 4 && reviews === 1)) parts.push(reviews === 1 ? "1 review" : `${reviews} reviews`);
  if (wanting > 0 && top !== 1) parts.push(`${wanting} want to watch`);
  return { title, detail: parts.length ? parts.join(" · ") : null };
}
