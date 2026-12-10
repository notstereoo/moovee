"use client";

import { FormEvent, useState } from "react";
import { useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";
import { posterUrl } from "@/lib/media";
import { publishCollection } from "@/lib/posts";
import { filmsText } from "@/lib/themes";
import type { Collection, CollectionItem } from "@/lib/types";
import { toast } from "./Toast";

const MAX_CAPTION = 280;

export function PublishCollectionButton({
  collection,
  items,
}: {
  collection: Collection;
  items: CollectionItem[];
}) {
  const router = useRouter();
  const [open, setOpen] = useState(false);
  const [caption, setCaption] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  if (collection.is_watch_later || collection.is_watched) return null;

  const remaining = MAX_CAPTION - caption.length;
  const cover = posterUrl(
    collection.cover_poster_path ?? items.find((i) => i.media?.poster_path)?.media?.poster_path ?? null,
    "w185",
  );

  async function onSubmit(e: FormEvent) {
    e.preventDefault();
    if (remaining < 0) return;
    setBusy(true);
    setError(null);
    try {
      const supabase = createClient();
      const {
        data: { user },
      } = await supabase.auth.getUser();
      if (!user) throw new Error("Not signed in");

      let next = collection;
      if (!collection.is_public) {
        const { error: pubErr } = await supabase
          .from("collections")
          .update({ is_public: true })
          .eq("id", collection.id)
          .eq("owner_id", user.id);
        if (pubErr) throw pubErr;
        next = { ...collection, is_public: true };
      }

      await publishCollection(supabase, user.id, next, items, caption);
      toast("Collection published");
      setOpen(false);
      setCaption("");
      router.refresh();
    } catch (err) {
      setError(err instanceof Error ? err.message : "Could not publish");
    } finally {
      setBusy(false);
    }
  }

  return (
    <>
      <button type="button" className="collection-chip-btn" onClick={() => setOpen(true)}>
        Publish
      </button>
      {open ? (
        <div className="sheet-scrim" role="dialog" aria-modal="true" aria-label="Publish collection">
          <button type="button" className="sheet-backdrop" aria-label="Close" onClick={() => setOpen(false)} />
          <form onSubmit={onSubmit} className="sheet-panel create-sheet">
            <div className="sheet-handle" aria-hidden />
            <div className="sheet-head">
              <div className="save-sheet-movie">
                {cover ? (
                  // eslint-disable-next-line @next/next/no-img-element
                  <img src={cover} alt="" className="save-sheet-poster" />
                ) : (
                  <span className="save-sheet-poster save-sheet-poster-empty" />
                )}
                <div className="min-w-0">
                  <p className="save-sheet-kicker">Publish to feed</p>
                  <h3 className="create-sheet-title">{collection.title}</h3>
                  <p className="save-sheet-meta">{filmsText(items.length)}</p>
                </div>
              </div>
              <button type="button" className="sheet-done" onClick={() => setOpen(false)}>
                Cancel
              </button>
            </div>

            <div className="create-sheet-body">
              <label className="create-field">
                <span>Caption</span>
                <textarea
                  value={caption}
                  onChange={(e) => setCaption(e.target.value)}
                  placeholder="Say something about this collection (optional)"
                  rows={4}
                  maxLength={MAX_CAPTION + 40}
                  autoFocus
                />
              </label>
              <p className={`publish-remaining${remaining < 0 ? " is-over" : ""}`}>
                Characters left: {remaining}
              </p>
              <p className="publish-hint">
                {collection.is_public
                  ? "Your followers will see this post, and it can show up in Discover."
                  : "This collection is private. Publishing makes it public so everyone can see it."}
              </p>
              {error ? <p className="create-error">{error}</p> : null}
              <button
                type="submit"
                disabled={busy || remaining < 0}
                className="btn-create-submit"
              >
                {busy ? "Publishing…" : "Publish"}
              </button>
            </div>
          </form>
        </div>
      ) : null}
    </>
  );
}
