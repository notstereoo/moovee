"use client";

import { useEffect } from "react";

export function TrailerModal({ videoKey, onClose }: { videoKey: string; onClose: () => void }) {
  useEffect(() => {
    function onKey(event: KeyboardEvent) {
      if (event.key === "Escape") onClose();
    }
    document.addEventListener("keydown", onKey);
    const previous = document.body.style.overflow;
    document.body.style.overflow = "hidden";
    return () => {
      document.removeEventListener("keydown", onKey);
      document.body.style.overflow = previous;
    };
  }, [onClose]);

  const src = `https://www.youtube.com/embed/${encodeURIComponent(videoKey)}?autoplay=1&playsinline=1`;

  return (
    <div className="trailer-modal" role="dialog" aria-modal="true" aria-label="Trailer">
      <button type="button" className="trailer-modal-backdrop" aria-label="Close trailer" onClick={onClose} />
      <div className="trailer-modal-panel">
        <button type="button" className="glass-circle text-xl leading-none" aria-label="Close" onClick={onClose} autoFocus>
          ×
        </button>
        <div className="trailer-embed">
          <iframe
            src={src}
            title="Trailer"
            allow="autoplay; encrypted-media; picture-in-picture"
            allowFullScreen
          />
        </div>
      </div>
    </div>
  );
}
