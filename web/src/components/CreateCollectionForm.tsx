"use client";

import { FormEvent, useState } from "react";
import { useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";
import { createCollection } from "@/lib/collections";

export function CreateCollectionForm() {
  const router = useRouter();
  const [open, setOpen] = useState(false);
  const [title, setTitle] = useState("");
  const [details, setDetails] = useState("");
  const [isPublic, setIsPublic] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  async function onSubmit(e: FormEvent) {
    e.preventDefault();
    if (!title.trim()) return;
    setBusy(true);
    setError(null);
    try {
      const supabase = createClient();
      const {
        data: { session },
      } = await supabase.auth.getSession();
      const user = session?.user;
      if (!user) throw new Error("Not signed in");
      const collection = await createCollection(supabase, user.id, { title, details, isPublic });
      setOpen(false);
      setTitle("");
      setDetails("");
      setIsPublic(true);
      router.push(`/collections/${collection.id}`);
      router.refresh();
    } catch (err) {
      setError(err instanceof Error ? err.message : "Failed");
    } finally {
      setBusy(false);
    }
  }

  return (
    <>
      <button type="button" onClick={() => setOpen(true)} className="btn-new-collection">
        <span className="btn-new-collection-plus" aria-hidden>
          +
        </span>
        New collection
      </button>
      {open ? (
        <div className="sheet-scrim" role="dialog" aria-modal="true" aria-label="New collection">
          <button type="button" className="sheet-backdrop" aria-label="Close" onClick={() => setOpen(false)} />
          <form onSubmit={onSubmit} className="sheet-panel create-sheet">
            <div className="sheet-handle" aria-hidden />
            <div className="sheet-head">
              <div>
                <p className="save-sheet-kicker">Collections</p>
                <h3 className="create-sheet-title">New collection</h3>
              </div>
              <button type="button" className="sheet-done" onClick={() => setOpen(false)}>
                Cancel
              </button>
            </div>

            <div className="create-sheet-body">
              <label className="create-field">
                <span>Title</span>
                <input
                  required
                  autoFocus
                  value={title}
                  onChange={(e) => setTitle(e.target.value)}
                  placeholder="e.g. Comfort rewatches"
                  maxLength={80}
                />
              </label>
              <label className="create-field">
                <span>Description</span>
                <textarea
                  value={details}
                  onChange={(e) => setDetails(e.target.value)}
                  placeholder="Optional"
                  rows={3}
                  maxLength={500}
                />
              </label>
              <label className="create-toggle">
                <input type="checkbox" checked={isPublic} onChange={(e) => setIsPublic(e.target.checked)} />
                <span>
                  <strong>Public</strong>
                  <em>Visible on your profile and in Discover</em>
                </span>
              </label>
              {error ? <p className="create-error">{error}</p> : null}
              <button type="submit" disabled={busy || !title.trim()} className="btn-create-submit">
                {busy ? "Creating…" : "Create collection"}
              </button>
            </div>
          </form>
        </div>
      ) : null}
    </>
  );
}
