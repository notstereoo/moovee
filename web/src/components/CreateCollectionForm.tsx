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
        data: { user },
      } = await supabase.auth.getUser();
      if (!user) throw new Error("Not signed in");
      const collection = await createCollection(supabase, user.id, { title, details, isPublic });
      setOpen(false);
      setTitle("");
      setDetails("");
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
      <button
        type="button"
        onClick={() => setOpen(true)}
        className="text-[22px] font-light leading-none text-[var(--tint)]"
        aria-label="New collection"
      >
        +
      </button>
      {open ? (
        <div className="fixed inset-0 z-50 flex items-end justify-center bg-black/40 p-0 sm:items-center sm:p-4">
          <form
            onSubmit={onSubmit}
            className="w-full max-w-md space-y-3 rounded-t-[20px] bg-[var(--bg-elevated)] p-5 sm:rounded-[20px]"
          >
            <h3 className="text-[17px] font-bold">New collection</h3>
            <input
              required
              value={title}
              onChange={(e) => setTitle(e.target.value)}
              placeholder="Title"
              className="w-full rounded-[10px] bg-[var(--bg)] px-3 py-3 outline-none"
            />
            <textarea
              value={details}
              onChange={(e) => setDetails(e.target.value)}
              placeholder="Description"
              rows={3}
              className="w-full rounded-[10px] bg-[var(--bg)] px-3 py-3 outline-none"
            />
            <label className="flex items-center gap-2 text-sm text-[var(--secondary)]">
              <input type="checkbox" checked={isPublic} onChange={(e) => setIsPublic(e.target.checked)} />
              Public
            </label>
            {error ? <p className="text-sm text-[#ff3b30]">{error}</p> : null}
            <div className="flex justify-end gap-4 pt-1">
              <button type="button" onClick={() => setOpen(false)} className="text-[var(--tint)]">
                Cancel
              </button>
              <button type="submit" disabled={busy} className="font-semibold text-[var(--tint)] disabled:opacity-60">
                {busy ? "…" : "Create"}
              </button>
            </div>
          </form>
        </div>
      ) : null}
    </>
  );
}
