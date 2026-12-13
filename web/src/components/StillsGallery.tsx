"use client";

import { useEffect, useState } from "react";
import { backdropUrl } from "@/lib/media";

export function StillsGallery({ paths }: { paths: string[] }) {
  const shots = paths.filter(Boolean).slice(0, 20);
  const [open, setOpen] = useState<number | null>(null);

  useEffect(() => {
    if (open == null) return;
    function onKey(event: KeyboardEvent) {
      if (event.key === "Escape") setOpen(null);
      if (event.key === "ArrowRight") {
        setOpen((index) => (index == null ? index : (index + 1) % shots.length));
      }
      if (event.key === "ArrowLeft") {
        setOpen((index) => (index == null ? index : (index - 1 + shots.length) % shots.length));
      }
    }
    document.addEventListener("keydown", onKey);
    const previous = document.body.style.overflow;
    document.body.style.overflow = "hidden";
    return () => {
      document.removeEventListener("keydown", onKey);
      document.body.style.overflow = previous;
    };
  }, [open, shots.length]);

  if (!shots.length) return null;

  const current = open != null ? backdropUrl(shots[open], "w1280") : null;

  return (
    <section className="space-y-3">
      <h2 className="text-[17px] font-semibold">Stills</h2>
      <div className="rail !px-0">
        {shots.map((path, index) => {
          const src = backdropUrl(path, "w780");
          if (!src) return null;
          return (
            <button
              key={`${path}-${index}`}
              type="button"
              className="still-card"
              aria-label={`Open still ${index + 1}`}
              onClick={() => setOpen(index)}
            >
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img src={src} alt="" />
            </button>
          );
        })}
      </div>
      {open != null && current ? (
        <div className="still-lightbox" role="dialog" aria-modal="true" aria-label="Still">
          <button type="button" className="still-lightbox-backdrop" aria-label="Close" onClick={() => setOpen(null)} />
          <div className="still-lightbox-bar">
            <button type="button" className="glass-circle text-xl leading-none" aria-label="Close" onClick={() => setOpen(null)}>
              ×
            </button>
            <p className="still-lightbox-count">
              {open + 1} / {shots.length}
            </p>
          </div>
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img src={current} alt="" className="still-lightbox-img" />
          {shots.length > 1 ? (
            <>
              <button
                type="button"
                className="still-nav still-nav-prev"
                aria-label="Previous still"
                onClick={() => setOpen((open - 1 + shots.length) % shots.length)}
              >
                ‹
              </button>
              <button
                type="button"
                className="still-nav still-nav-next"
                aria-label="Next still"
                onClick={() => setOpen((open + 1) % shots.length)}
              >
                ›
              </button>
            </>
          ) : null}
        </div>
      ) : null}
    </section>
  );
}
