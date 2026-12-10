"use client";

import { useRouter } from "next/navigation";
import { FormEvent, useState, useTransition } from "react";
import { createClient } from "@/lib/supabase/client";
import { collectionThemes, customThemeCode, themeCssVars, themeForId } from "@/lib/themes";
import type { Collection } from "@/lib/types";
import { toast } from "./Toast";

export function CollectionEditor({ collection }: { collection: Collection }) {
  const router = useRouter();
  const [open, setOpen] = useState(false);
  const [title, setTitle] = useState(collection.title);
  const [details, setDetails] = useState(collection.details ?? "");
  const [isPublic, setPublic] = useState(collection.is_public);
  const [themeId, setThemeId] = useState(collection.theme_id || "ember");
  const [customTop, setCustomTop] = useState("#F2552C");
  const [customBottom, setCustomBottom] = useState("#A8153B");
  const [pending, start] = useTransition();

  const preview = themeForId(themeId, title);

  function useCustom() {
    const top = Number.parseInt(customTop.replace("#", ""), 16);
    const bottom = Number.parseInt(customBottom.replace("#", ""), 16);
    if (Number.isNaN(top) || Number.isNaN(bottom)) {
      toast("Invalid colors");
      return;
    }
    setThemeId(customThemeCode(top, bottom));
  }

  function onSubmit(e: FormEvent) {
    e.preventDefault();
    start(async () => {
      try {
        const supabase = createClient();
        const { error } = await supabase
          .from("collections")
          .update({
            title: title.trim().slice(0, 80) || "Untitled",
            details: details.trim().slice(0, 500),
            is_public: isPublic,
            theme_id: themeId,
          })
          .eq("id", collection.id);
        if (error) throw error;
        toast("Collection updated");
        setOpen(false);
        router.refresh();
      } catch (err) {
        toast(err instanceof Error ? err.message : "Could not save");
      }
    });
  }

  if (collection.is_watch_later || collection.is_watched) return null;

  return (
    <>
      <button type="button" className="collection-chip-btn" onClick={() => setOpen(true)}>
        Edit
      </button>
      {open ? (
        <div className="fixed inset-0 z-[90] flex items-end justify-center bg-black/45 md:items-center">
          <button type="button" className="absolute inset-0" aria-label="Close" onClick={() => setOpen(false)} />
          <form
            onSubmit={onSubmit}
            className="relative z-[1] max-h-[85vh] w-full max-w-lg space-y-4 overflow-y-auto rounded-t-[24px] bg-[var(--bg-elevated)] p-5 md:rounded-[24px]"
          >
            <div className="flex items-center justify-between">
              <h2 className="text-lg font-bold">Edit collection</h2>
              <button type="button" className="text-sm font-semibold text-[var(--tint)]" onClick={() => setOpen(false)}>
                Cancel
              </button>
            </div>
            <label className="block space-y-1 text-sm">
              <span className="font-medium">Title</span>
              <input
                value={title}
                onChange={(e) => setTitle(e.target.value)}
                maxLength={80}
                className="w-full rounded-xl border border-[var(--separator)] bg-[var(--bg)] px-3 py-2 outline-none focus:border-[var(--tint)]"
              />
            </label>
            <label className="block space-y-1 text-sm">
              <span className="font-medium">Details</span>
              <textarea
                value={details}
                onChange={(e) => setDetails(e.target.value)}
                maxLength={500}
                rows={3}
                className="w-full rounded-xl border border-[var(--separator)] bg-[var(--bg)] px-3 py-2 outline-none focus:border-[var(--tint)]"
              />
            </label>
            <label className="flex items-center gap-2 text-sm font-medium">
              <input type="checkbox" checked={isPublic} onChange={(e) => setPublic(e.target.checked)} />
              Public
            </label>

            <div
              className="h-16 overflow-hidden rounded-[16px]"
              style={
                {
                  ...themeCssVars(preview),
                  background: "linear-gradient(135deg, var(--c1-light), var(--c2-light))",
                } as React.CSSProperties
              }
            />

            <div className="space-y-2">
              <p className="text-sm font-medium">Theme</p>
              <div className="grid grid-cols-4 gap-2 sm:grid-cols-6">
                {collectionThemes.map((t) => (
                  <button
                    key={t.id}
                    type="button"
                    title={t.name}
                    onClick={() => setThemeId(t.id)}
                    className={`h-10 rounded-xl border-2 ${
                      themeId === t.id ? "border-[var(--label)]" : "border-transparent"
                    }`}
                    style={{
                      background: `linear-gradient(135deg, ${t.lightTop}, ${t.lightBottom})`,
                    }}
                  />
                ))}
              </div>
            </div>

            <div className="flex flex-wrap items-end gap-3">
              <label className="text-sm">
                <span className="mb-1 block font-medium">Custom top</span>
                <input type="color" value={customTop} onChange={(e) => setCustomTop(e.target.value)} />
              </label>
              <label className="text-sm">
                <span className="mb-1 block font-medium">Custom bottom</span>
                <input type="color" value={customBottom} onChange={(e) => setCustomBottom(e.target.value)} />
              </label>
              <button
                type="button"
                onClick={useCustom}
                className="rounded-full border border-[var(--separator)] px-3 py-1.5 text-xs font-semibold"
              >
                Use custom
              </button>
            </div>

            <button
              type="submit"
              disabled={pending}
              className="w-full rounded-full bg-[var(--tint)] py-3 text-sm font-semibold text-white disabled:opacity-50"
            >
              {pending ? "Saving…" : "Save"}
            </button>
          </form>
        </div>
      ) : null}
    </>
  );
}
