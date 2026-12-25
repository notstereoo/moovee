"use client";

import Link from "next/link";
import { useEffect, useState } from "react";
import type { ProofPerson } from "@/lib/socialProof";
import { proofSummary } from "@/lib/socialProof";
import { avatarPublicUrl } from "@/lib/media";

function Avatar({ person, size }: { person: ProofPerson; size: number }) {
  const src = avatarPublicUrl(person.avatar_path);
  const style = { width: size, height: size };
  return src ? (
    // eslint-disable-next-line @next/next/no-img-element
    <img src={src} alt="" className="proof-avatar" style={style} />
  ) : (
    <span className="proof-avatar grid place-items-center text-xs font-bold" style={style}>
      {person.name.slice(0, 1).toUpperCase()}
    </span>
  );
}

/** Матовая плашка на краю обложки; по нажатию — кто что сделал. */
export function SocialProof({ people, title }: { people: ProofPerson[]; title: string }) {
  const [open, setOpen] = useState(false);
  const [shown, setShown] = useState<string[]>([]);
  const summary = proofSummary(people);

  useEffect(() => {
    if (!open) return;
    const onKey = (event: KeyboardEvent) => event.key === "Escape" && setOpen(false);
    document.addEventListener("keydown", onKey);
    const previous = document.body.style.overflow;
    document.body.style.overflow = "hidden";
    return () => {
      document.removeEventListener("keydown", onKey);
      document.body.style.overflow = previous;
    };
  }, [open]);

  if (!summary) return null;

  return (
    <>
      <button type="button" className="proof-badge" onClick={() => setOpen(true)}>
        <span className="flex shrink-0 -space-x-2">
          {people.slice(0, 3).map((person) => (
            <Avatar key={person.user_id} person={person} size={28} />
          ))}
        </span>
        <span className="min-w-0 text-left">
          <span className="block truncate text-[14px] font-semibold leading-tight">{summary.title}</span>
          {summary.detail ? (
            <span className="block truncate text-[11px] leading-tight text-white/65">{summary.detail}</span>
          ) : null}
        </span>
        <span aria-hidden className="text-white/65">›</span>
      </button>

      {open ? (
        <div className="sheet-scrim" role="dialog" aria-modal="true" aria-label={title}>
          <button type="button" className="sheet-backdrop" aria-label="Close" onClick={() => setOpen(false)} />
          <div className="sheet-panel text-left">
            <div className="sheet-head !items-center">
              <p className="min-w-0 truncate font-semibold">{title}</p>
              <button type="button" className="sheet-done" onClick={() => setOpen(false)} autoFocus>
                Done
              </button>
            </div>
            <ul className="overflow-y-auto px-[18px] pb-4">
              {people.map((person) => (
                <li key={person.user_id} className="flex gap-3 border-b border-[var(--separator)] py-3 last:border-0">
                  <Link href={`/u/${person.username}`} className="shrink-0">
                    <Avatar person={person} size={44} />
                  </Link>
                  <div className="min-w-0 flex-1 space-y-1.5">
                    <Link href={`/u/${person.username}`} className="block truncate font-semibold">
                      {person.name}
                    </Link>
                    <div className="flex flex-wrap gap-1.5">
                      {person.rating != null ? <span className="proof-tag">★ {person.rating}</span> : null}
                      {person.favorite ? <span className="proof-tag">♥ Favorite</span> : null}
                      {person.watched ? <span className="proof-tag">Watched</span> : null}
                      {person.saved && !person.watched ? <span className="proof-tag">Wants to watch</span> : null}
                      {person.lists.map((list, index) => (
                        <span key={index} className="proof-tag">In “{list}”</span>
                      ))}
                    </div>
                    {person.review ? (
                      person.has_spoilers && !shown.includes(person.user_id) ? (
                        <button type="button" className="sheet-link" onClick={() => setShown([...shown, person.user_id])}>
                          Review with spoilers — show
                        </button>
                      ) : (
                        <p className="line-clamp-4 text-sm text-[var(--secondary)]">{person.review}</p>
                      )
                    ) : null}
                  </div>
                </li>
              ))}
            </ul>
          </div>
        </div>
      ) : null}
    </>
  );
}
