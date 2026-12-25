"use client";

import { useEffect, useRef, useState } from "react";
import { MovieRow } from "./MovieRow";
import { arrange, loadRotation, markOpened, markSeen, saveRotation } from "@/lib/pickRotation";
import type { Movie } from "@/lib/types";

const ROW_SIZE = 20;

/** Персональный ряд: то, что уже не раз показывали и не сохранили, уступает место следующему. */
export function RotatingRow({ title, movies, userId }: { title: string; movies: Movie[]; userId: string }) {
  const [shown, setShown] = useState<Movie[] | null>(null);
  const root = useRef<HTMLDivElement>(null);
  const signature = movies.map((m) => m.id).join(",");

  useEffect(() => {
    // localStorage есть только в браузере, поэтому порядок выбирается после отрисовки на сервере.
    // eslint-disable-next-line react-hooks/set-state-in-effect
    setShown(arrange(loadRotation(userId), movies, ROW_SIZE, Date.now()));
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [signature, userId]);

  useEffect(() => {
    const element = root.current;
    if (!element || !shown) return;
    const observer = new IntersectionObserver(
      (entries) => {
        const visible = entries.filter((e) => e.isIntersecting);
        if (!visible.length) return;
        const rotation = loadRotation(userId);
        for (const e of visible) {
          markSeen(rotation, Number((e.target as HTMLElement).dataset.titleId), Date.now());
          observer.unobserve(e.target);
        }
        saveRotation(userId, rotation);
      },
      { threshold: 0.6 },
    );
    element.querySelectorAll<HTMLAnchorElement>("a.poster-link").forEach((link) => {
      link.dataset.titleId = link.getAttribute("href")?.split("/").pop() ?? "";
      observer.observe(link);
    });
    return () => observer.disconnect();
  }, [shown, userId]);

  return (
    <div
      ref={root}
      // До выбора порядка ряд занимает место, но не виден: иначе постеры подменились бы на глазах.
      style={shown ? undefined : { visibility: "hidden" }}
      onClickCapture={(event) => {
        const link = (event.target as HTMLElement).closest('a[href^="/title/"]');
        const id = Number(link?.getAttribute("href")?.split("/").pop());
        if (!id) return;
        const rotation = loadRotation(userId);
        markOpened(rotation, id, Date.now());
        saveRotation(userId, rotation);
      }}
    >
      <MovieRow title={title} movies={shown ?? movies.slice(0, ROW_SIZE)} />
    </div>
  );
}
