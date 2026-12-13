"use client";

import { useEffect, useSyncExternalStore } from "react";
import { savedMovieIds } from "./collections";
import { DEMO_MODE, demoCollections, demoItems } from "./demo";
import { appMediaId } from "./media";
import { createClient } from "./supabase/client";

// Один на вкладку набор «что сохранено»: по нему все «+» становятся галочками.
let loaded = new Set<number>();
/** Изменения этой сессии: они новее того, что ещё может догружаться. */
let changes = new Map<number, boolean>();
let loading: Promise<void> | null = null;
let ownerId: string | null = null;
let generation = 0;
const listeners = new Set<() => void>();

/** Списки демо-режима в памяти вкладки: id списка → id фильмов. */
export const demoMembership = new Map<string, Set<number>>(
  demoCollections.map((c) => [
    c.id,
    new Set((demoItems[c.id] ?? []).map((i) => appMediaId(i.media_type, i.tmdb_id))),
  ]),
);

function emit() {
  listeners.forEach((l) => l());
}

function subscribe(listener: () => void) {
  listeners.add(listener);
  return () => {
    listeners.delete(listener);
  };
}

function load(): Promise<void> {
  if (loading) return loading;
  const started = generation;
  loading = (async () => {
    let ids: Set<number>;
    if (DEMO_MODE) {
      ids = new Set(
        demoCollections
          .filter((c) => !c.is_watched)
          .flatMap((c) => [...(demoMembership.get(c.id) ?? [])]),
      );
    } else {
      const supabase = createClient();
      const {
        data: { user },
      } = await supabase.auth.getUser();
      if (started !== generation) return;
      ownerId = user?.id ?? null;
      ids = user ? await savedMovieIds(supabase, user.id) : new Set();
    }
    if (started !== generation) return;
    loaded = ids;
    emit();
  })().catch(() => {
    // Повторим при следующем появлении кнопки.
    if (started === generation) loading = null;
  });
  return loading;
}

/** Сменился пользователь — забываем чужие галочки и загружаем свои. */
export function syncSavedOwner(userId: string | null) {
  if (ownerId === userId) return;
  generation += 1;
  ownerId = userId;
  loaded = new Set();
  changes = new Map();
  loading = null;
  emit();
  if (userId) void load();
}

export function setMovieSaved(movieId: number, saved: boolean) {
  changes.set(movieId, saved);
  emit();
}

export function useIsSaved(movieId: number): boolean {
  useEffect(() => {
    void load();
  }, []);
  return useSyncExternalStore(
    subscribe,
    () => changes.get(movieId) ?? loaded.has(movieId),
    () => false,
  );
}
