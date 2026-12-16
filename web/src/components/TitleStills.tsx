"use client";

import { useEffect, useState } from "react";
import { StillsGallery } from "./StillsGallery";
import { titleBackdropPaths } from "@/lib/tmdb";

/** Кадры грузятся после first paint — не блокируют title page. */
export function TitleStills({ id }: { id: number }) {
  const [paths, setPaths] = useState<string[]>([]);

  useEffect(() => {
    let cancelled = false;
    let idleId: number | null = null;
    let timeoutId: number | null = null;
    const run = () => {
      void titleBackdropPaths(id)
        .then((next) => {
          if (!cancelled) setPaths(next);
        })
        .catch(() => {});
    };
    if (typeof window.requestIdleCallback === "function") {
      idleId = window.requestIdleCallback(run, { timeout: 1200 });
    } else {
      timeoutId = window.setTimeout(run, 200);
    }
    return () => {
      cancelled = true;
      if (idleId != null) window.cancelIdleCallback(idleId);
      if (timeoutId != null) window.clearTimeout(timeoutId);
    };
  }, [id]);

  if (!paths.length) return null;
  return <StillsGallery paths={paths} />;
}
