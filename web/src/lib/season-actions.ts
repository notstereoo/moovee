"use server";

import { seasonDetails as loadSeason } from "@/lib/tmdb";
import type { SeasonDetail } from "@/lib/types";

/** Server action so the client can load episodes without bundling the TMDB client. */
export async function seasonDetails(tvId: number, seasonNumber: number): Promise<SeasonDetail> {
  if (!Number.isFinite(tvId) || !Number.isFinite(seasonNumber)) {
    throw new Error("Invalid season");
  }
  return loadSeason(tvId, seasonNumber);
}
