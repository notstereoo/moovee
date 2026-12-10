"use client";

import { useCallback, useEffect, useRef, useState, type CSSProperties } from "react";
import { createPortal } from "react-dom";
import {
  cacheFavoriteTitles,
  pickBurstEmojis,
  readCachedFavoriteTitles,
} from "@/lib/logoBurst";
import { DEMO_MODE, demoMovies } from "@/lib/demo";
import { createClient } from "@/lib/supabase/client";

type Particle = {
  id: number;
  emoji: string;
  x: number;
  y: number;
  dx: number;
  dy: number;
  rot: number;
  scale: number;
  duration: number;
};

let particleSeq = 0;

function burstFromPoint(x: number, y: number, titles: string[]): Particle[] {
  const reduced =
    typeof window !== "undefined" &&
    window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  const count = reduced ? 6 : 16 + Math.floor(Math.random() * 8);
  const emojis = pickBurstEmojis(count, titles);
  return emojis.map((emoji) => {
    const angle = Math.random() * Math.PI * 2;
    const dist = reduced ? 40 + Math.random() * 50 : 70 + Math.random() * 140;
    return {
      id: ++particleSeq,
      emoji,
      x,
      y,
      dx: Math.cos(angle) * dist,
      dy: Math.sin(angle) * dist - (reduced ? 20 : 40 + Math.random() * 50),
      rot: (Math.random() * 2 - 1) * (reduced ? 40 : 120),
      scale: 0.85 + Math.random() * 0.55,
      duration: reduced ? 650 : 900 + Math.random() * 500,
    };
  });
}

export function useLogoEmojiBurst() {
  const [particles, setParticles] = useState<Particle[]>([]);
  const titlesRef = useRef<string[]>([]);
  const mounted = useRef(false);

  useEffect(() => {
    mounted.current = true;
    titlesRef.current = readCachedFavoriteTitles();

    if (DEMO_MODE) {
      const titles = demoMovies.slice(0, 12).map((m) => m.title);
      titlesRef.current = titles;
      cacheFavoriteTitles(titles);
      return;
    }

    let cancelled = false;
    (async () => {
      try {
        const supabase = createClient();
        const {
          data: { session },
        } = await supabase.auth.getSession();
        if (!session?.user || cancelled) return;
        const uid = session.user.id;
        const [movies, series] = await Promise.all([
          supabase
            .from("favorite_movies")
            .select("media(title)")
            .eq("user_id", uid)
            .limit(20),
          supabase
            .from("favorite_series")
            .select("media(title)")
            .eq("user_id", uid)
            .limit(20),
        ]);
        const titles: string[] = [];
        for (const row of [...(movies.data ?? []), ...(series.data ?? [])]) {
          const media = row.media as
            | { title?: string }
            | { title?: string }[]
            | null;
          const item = Array.isArray(media) ? media[0] : media;
          if (item?.title) titles.push(item.title);
        }
        if (!cancelled && titles.length) {
          titlesRef.current = titles;
          cacheFavoriteTitles(titles);
        }
      } catch {
        /* ignore — работаем на кэше / трендах недели */
      }
    })();

    return () => {
      cancelled = true;
      mounted.current = false;
    };
  }, []);

  const fire = useCallback((origin: DOMRect | { left: number; top: number; width: number; height: number }) => {
    const x = origin.left + origin.width / 2;
    const y = origin.top + origin.height / 2;
    const next = burstFromPoint(x, y, titlesRef.current);
    setParticles((prev) => [...prev, ...next]);
    const maxMs = Math.max(...next.map((p) => p.duration)) + 80;
    window.setTimeout(() => {
      if (!mounted.current) return;
      const ids = new Set(next.map((p) => p.id));
      setParticles((prev) => prev.filter((p) => !ids.has(p.id)));
    }, maxMs);
  }, []);

  const layer =
    typeof document !== "undefined" && particles.length > 0
      ? createPortal(
          <div className="logo-burst" aria-hidden>
            {particles.map((p) => (
              <span
                key={p.id}
                className="logo-burst-emoji"
                style={
                  {
                    left: p.x,
                    top: p.y,
                    "--dx": `${p.dx}px`,
                    "--dy": `${p.dy}px`,
                    "--rot": `${p.rot}deg`,
                    "--scale": p.scale,
                    "--dur": `${p.duration}ms`,
                  } as CSSProperties
                }
              >
                {p.emoji}
              </span>
            ))}
          </div>,
          document.body,
        )
      : null;

  return { fire, layer };
}
