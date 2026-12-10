"use client";

import { Settings } from "lucide-react";
import { useRouter } from "next/navigation";
import { FormEvent, useEffect, useState, useTransition } from "react";
import { backdropUrl } from "@/lib/media";
import { createClient } from "@/lib/supabase/client";
import { toast } from "./Toast";

/** Проверенные TMDB backdrops — быстрый выбор баннера без ручного path. */
const BANNER_PICKS = [
  { path: "/s3TBrRGB1iav7gFOCNx3H31MoES.jpg", title: "Inception" },
  { path: "/52AfXWuXCHn3UjD17rBruA9f5qb.jpg", title: "Fight Club" },
  { path: "/tmU7GeKVybMWFButWEGl2M4GeiP.jpg", title: "The Godfather" },
  { path: "/zfbjgQE1uSd9wiPTX4VzsLi0rGG.jpg", title: "Shawshank" },
  { path: "/zb6fM1CX41D9rF9hdgclu0peUmy.jpg", title: "Schindler" },
  { path: "/9PkD28H0uYEi4iCOXOiSXvBl9w9.jpg", title: "Interstellar" },
] as const;

export function ProfileEditor({
  initial,
  compact = false,
}: {
  initial: {
    display_name: string;
    bio: string;
    is_private: boolean;
    banner_backdrop: string;
  };
  compact?: boolean;
}) {
  const router = useRouter();
  const [open, setOpen] = useState(false);
  const [name, setName] = useState(initial.display_name);
  const [bio, setBio] = useState(initial.bio);
  const [isPrivate, setPrivate] = useState(initial.is_private);
  const [banner, setBanner] = useState(initial.banner_backdrop);
  const [pending, start] = useTransition();

  useEffect(() => {
    setName(initial.display_name);
    setBio(initial.bio);
    setPrivate(initial.is_private);
    setBanner(initial.banner_backdrop);
  }, [initial.display_name, initial.bio, initial.is_private, initial.banner_backdrop]);

  function openEditor() {
    setName(initial.display_name);
    setBio(initial.bio);
    setPrivate(initial.is_private);
    setBanner(initial.banner_backdrop);
    setOpen(true);
  }

  function onSubmit(e: FormEvent) {
    e.preventDefault();
    start(async () => {
      try {
        const supabase = createClient();
        const {
          data: { user },
        } = await supabase.auth.getUser();
        if (!user) throw new Error("Not signed in");
        const payload = {
          display_name: name.trim().slice(0, 40),
          bio: bio.trim().slice(0, 160),
          is_private: isPrivate,
          banner_backdrop: banner.trim(),
        };
        const { data, error } = await supabase
          .from("profiles")
          .update(payload)
          .eq("id", user.id)
          .select("id")
          .maybeSingle();
        if (error) throw error;
        if (!data) throw new Error("Profile update blocked — check permissions");
        toast("Profile updated");
        setOpen(false);
        router.refresh();
      } catch (err) {
        toast(err instanceof Error ? err.message : "Could not save");
      }
    });
  }

  return (
    <>
      <button
        type="button"
        className={
          compact
            ? "profile-edit-btn"
            : "rounded-full border border-[var(--separator)] bg-[var(--bg-elevated)] px-4 py-2 text-sm font-semibold"
        }
        onClick={openEditor}
        aria-label="Edit profile"
        title="Edit profile"
      >
        {compact ? <Settings size={20} strokeWidth={1.75} aria-hidden /> : "Edit profile"}
      </button>
      {open ? (
        <div className="fixed inset-0 z-[90] flex items-end justify-center bg-black/40 md:items-center">
          <button type="button" className="absolute inset-0" aria-label="Close" onClick={() => setOpen(false)} />
          <form
            onSubmit={onSubmit}
            className="relative z-[1] max-h-[90vh] w-full max-w-lg space-y-4 overflow-y-auto rounded-t-[24px] bg-[var(--bg-elevated)] p-5 md:rounded-[24px]"
          >
            <div className="flex items-center justify-between">
              <h2 className="text-lg font-bold">Edit profile</h2>
              <button type="button" className="text-sm font-semibold text-[var(--tint)]" onClick={() => setOpen(false)}>
                Cancel
              </button>
            </div>
            <label className="block space-y-1 text-sm">
              <span className="font-medium">Display name</span>
              <input
                value={name}
                onChange={(e) => setName(e.target.value)}
                maxLength={40}
                className="w-full rounded-xl border border-[var(--separator)] bg-[var(--bg)] px-3 py-2 outline-none focus:border-[var(--tint)]"
              />
            </label>
            <label className="block space-y-1 text-sm">
              <span className="font-medium">Bio</span>
              <textarea
                value={bio}
                onChange={(e) => setBio(e.target.value)}
                maxLength={160}
                rows={3}
                className="w-full rounded-xl border border-[var(--separator)] bg-[var(--bg)] px-3 py-2 outline-none focus:border-[var(--tint)]"
              />
            </label>
            <div className="space-y-2 text-sm">
              <span className="font-medium">Banner</span>
              <div className="profile-banner-picks">
                {BANNER_PICKS.map((pick) => {
                  const src = backdropUrl(pick.path, "w780");
                  const on = (banner || BANNER_PICKS[0].path) === pick.path;
                  return (
                    <button
                      key={pick.path}
                      type="button"
                      className={`profile-banner-pick${on ? " is-on" : ""}`}
                      onClick={() => setBanner(pick.path)}
                      title={pick.title}
                      aria-label={pick.title}
                      aria-pressed={on}
                    >
                      {/* eslint-disable-next-line @next/next/no-img-element */}
                      {src ? <img src={src} alt="" /> : null}
                    </button>
                  );
                })}
              </div>
            </div>
            <label className="flex items-center gap-2 text-sm font-medium">
              <input type="checkbox" checked={isPrivate} onChange={(e) => setPrivate(e.target.checked)} />
              Private profile
            </label>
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
