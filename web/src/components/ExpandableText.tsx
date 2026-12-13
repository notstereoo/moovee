"use client";

import { useLayoutEffect, useRef, useState } from "react";

export function ExpandableText({ text, lines = 3 }: { text: string; lines?: number }) {
  const clampRef = useRef<HTMLParagraphElement>(null);
  const fullRef = useRef<HTMLParagraphElement>(null);
  const [expanded, setExpanded] = useState(false);
  const [overflows, setOverflows] = useState(false);

  useLayoutEffect(() => {
    const full = fullRef.current;
    const clamp = clampRef.current;
    if (!full || !clamp || expanded) return;
    const measure = () => {
      setOverflows(full.getBoundingClientRect().height > clamp.getBoundingClientRect().height + 1);
    };
    measure();
    const observer = new ResizeObserver(measure);
    observer.observe(clamp.parentElement ?? clamp);
    return () => observer.disconnect();
  }, [text, lines, expanded]);

  if (!text) return null;

  const canToggle = overflows || expanded;

  return (
    <div className="relative max-w-3xl">
      <p
        ref={clampRef}
        className={`text-[15px] leading-6 text-[var(--secondary)]${expanded ? "" : " line-clamp-3"}${canToggle ? " cursor-pointer" : ""}`}
        onClick={() => {
          if (canToggle) setExpanded((value) => !value);
        }}
      >
        {text}
      </p>
      <p
        ref={fullRef}
        aria-hidden
        className="pointer-events-none absolute inset-x-0 top-0 -z-10 text-[15px] leading-6 opacity-0"
      >
        {text}
      </p>
      {canToggle ? (
        <button
          type="button"
          className="mt-1.5 text-[15px] font-semibold text-[var(--secondary)]"
          aria-expanded={expanded}
          onClick={() => setExpanded((value) => !value)}
        >
          {expanded ? "less" : "more"}
        </button>
      ) : null}
    </div>
  );
}
