"use client";

import { Pencil } from "lucide-react";
import { useRouter } from "next/navigation";
import { FormEvent, useEffect, useState, useTransition } from "react";
import { DEMO_MODE } from "@/lib/demo";
import { avatarPublicUrl, backdropUrl, mediaParts, posterUrl } from "@/lib/media";
import { createClient } from "@/lib/supabase/client";
import { search, titleExtras } from "@/lib/tmdb";
import type { Movie } from "@/lib/types";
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

async function cropSquareJpeg(file: File, size = 512): Promise<Blob> {
  const bitmap = await createImageBitmap(file);
  const side = Math.min(bitmap.width, bitmap.height);
  const sx = (bitmap.width - side) / 2;
  const sy = (bitmap.height - side) / 2;
  const canvas = document.createElement("canvas");
  canvas.width = size;
  canvas.height = size;
  const ctx = canvas.getContext("2d");
  if (!ctx) throw new Error("Canvas unavailable");
  ctx.drawImage(bitmap, sx, sy, side, side, 0, 0, size, size);
  bitmap.close();
  return new Promise((resolve, reject) => {
    canvas.toBlob(
      (blob) => (blob ? resolve(blob) : reject(new Error("Could not encode avatar"))),
      "image/jpeg",
      0.82,
    );
  });
}

export function ProfileEditor({
  initial,
  compact = false,
  startOpen = false,
}: {
  initial: {
    display_name: string;
    bio: string;
    is_private: boolean;
    banner_backdrop: string;
    banner_poster?: string;
    banner_title?: string;
    banner_media_type?: "movie" | "tv" | null;
    banner_tmdb_id?: number | null;
    avatar_path?: string | null;
  };
  compact?: boolean;
  startOpen?: boolean;
}) {
  const router = useRouter();
  const [open, setOpen] = useState(startOpen);
  const [trackedStart, setTrackedStart] = useState(startOpen);
  if (startOpen !== trackedStart) {
    setTrackedStart(startOpen);
    if (startOpen) setOpen(true);
  }
  const [name, setName] = useState(initial.display_name);
  const [bio, setBio] = useState(initial.bio);
  const [isPrivate, setPrivate] = useState(initial.is_private);
  const [banner, setBanner] = useState(initial.banner_backdrop);
  const [bannerPoster, setBannerPoster] = useState(initial.banner_poster ?? "");
  const [bannerTitle, setBannerTitle] = useState(initial.banner_title ?? "");
  const [bannerMediaType, setBannerMediaType] = useState<"movie" | "tv" | null>(
    initial.banner_media_type ?? null,
  );
  const [bannerTmdbId, setBannerTmdbId] = useState<number | null>(
    initial.banner_tmdb_id ?? null,
  );
  const [avatarPath, setAvatarPath] = useState(initial.avatar_path ?? null);
  const [avatarPreview, setAvatarPreview] = useState<string | null>(null);
  const [avatarBlob, setAvatarBlob] = useState<Blob | null>(null);
  const [removeAvatar, setRemoveAvatar] = useState(false);
  const [movieQuery, setMovieQuery] = useState("");
  const [movieHits, setMovieHits] = useState<Movie[]>([]);
  const [stillPaths, setStillPaths] = useState<string[]>([]);
  const [stillsMovie, setStillsMovie] = useState<Movie | null>(null);
  const [trackedInitial, setTrackedInitial] = useState(initial);
  const [pending, start] = useTransition();

  if (
    initial.display_name !== trackedInitial.display_name ||
    initial.bio !== trackedInitial.bio ||
    initial.is_private !== trackedInitial.is_private ||
    initial.banner_backdrop !== trackedInitial.banner_backdrop ||
    initial.avatar_path !== trackedInitial.avatar_path
  ) {
    setTrackedInitial(initial);
    setName(initial.display_name);
    setBio(initial.bio);
    setPrivate(initial.is_private);
    setBanner(initial.banner_backdrop);
    setBannerPoster(initial.banner_poster ?? "");
    setBannerTitle(initial.banner_title ?? "");
    setBannerMediaType(initial.banner_media_type ?? null);
    setBannerTmdbId(initial.banner_tmdb_id ?? null);
    setAvatarPath(initial.avatar_path ?? null);
  }

  useEffect(() => {
    if (movieQuery.trim().length < 2) {
      setMovieHits([]);
      return;
    }
    const t = window.setTimeout(() => {
      void Promise.all([search(movieQuery.trim(), 1, false), search(movieQuery.trim(), 1, true)])
        .then(([movies, series]) => {
          setMovieHits([...movies.results, ...series.results].slice(0, 8));
        })
        .catch(() => setMovieHits([]));
    }, 300);
    return () => window.clearTimeout(t);
  }, [movieQuery]);

  function close() {
    setOpen(false);
    setAvatarBlob(null);
    setAvatarPreview(null);
    setRemoveAvatar(false);
    setMovieQuery("");
    setStillPaths([]);
    setStillsMovie(null);
    if (startOpen) router.replace("/profile", { scroll: false });
  }

  function openEditor() {
    setName(initial.display_name);
    setBio(initial.bio);
    setPrivate(initial.is_private);
    setBanner(initial.banner_backdrop);
    setBannerPoster(initial.banner_poster ?? "");
    setBannerTitle(initial.banner_title ?? "");
    setBannerMediaType(initial.banner_media_type ?? null);
    setBannerTmdbId(initial.banner_tmdb_id ?? null);
    setAvatarPath(initial.avatar_path ?? null);
    setAvatarBlob(null);
    setAvatarPreview(null);
    setRemoveAvatar(false);
    setOpen(true);
  }

  async function onAvatarFile(file: File | null) {
    if (!file) return;
    try {
      const blob = await cropSquareJpeg(file);
      setAvatarBlob(blob);
      setRemoveAvatar(false);
      setAvatarPreview(URL.createObjectURL(blob));
    } catch {
      toast("Could not process photo");
    }
  }

  async function pickMovieStills(movie: Movie) {
    setStillsMovie(movie);
    setMovieHits([]);
    setMovieQuery(movie.title);
    try {
      const extras = await titleExtras(movie.id);
      const paths = [
        movie.backdropPath,
        ...extras.backdrops.map((b) => b.path),
        movie.posterPath,
        ...extras.posters.map((p) => p.path),
      ].filter((p): p is string => Boolean(p));
      const unique = [...new Set(paths)].slice(0, 24);
      setStillPaths(unique);
    } catch {
      setStillPaths(
        [movie.backdropPath, movie.posterPath].filter((p): p is string => Boolean(p)),
      );
    }
  }

  function applyStill(path: string) {
    if (!stillsMovie) return;
    const parts = mediaParts(stillsMovie.id);
    setBanner(path);
    setBannerPoster(stillsMovie.posterPath ?? "");
    setBannerTitle(stillsMovie.title);
    setBannerMediaType(parts.mediaType);
    setBannerTmdbId(parts.tmdbId);
  }

  function onSubmit(e: FormEvent) {
    e.preventDefault();
    start(async () => {
      try {
        if (DEMO_MODE) {
          toast("Demo mode — sign in to save");
          return;
        }
        const supabase = createClient();
        const {
          data: { user },
        } = await supabase.auth.getUser();
        if (!user) throw new Error("Not signed in");

        let nextAvatarPath = avatarPath;
        if (removeAvatar && avatarPath) {
          await supabase.storage.from("avatars").remove([avatarPath]);
          nextAvatarPath = null;
        } else if (avatarBlob) {
          const path = `${user.id.toLowerCase()}/avatar.jpg`;
          const { error: upErr } = await supabase.storage
            .from("avatars")
            .upload(path, avatarBlob, {
              contentType: "image/jpeg",
              upsert: true,
              cacheControl: "3600",
            });
          if (upErr) throw upErr;
          nextAvatarPath = path;
        }

        const payload = {
          display_name: name.trim().slice(0, 40),
          bio: bio.trim().slice(0, 160),
          is_private: isPrivate,
          banner_backdrop: banner.trim(),
          banner_poster: bannerPoster.trim(),
          banner_title: bannerTitle.trim(),
          banner_media_type: bannerMediaType,
          banner_tmdb_id: bannerTmdbId,
          avatar_path: nextAvatarPath,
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
        close();
        router.refresh();
      } catch (err) {
        toast(err instanceof Error ? err.message : "Could not save");
      }
    });
  }

  const shownAvatar =
    avatarPreview ?? (removeAvatar ? null : avatarPublicUrl(avatarPath));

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
        {compact ? <Pencil size={20} strokeWidth={1.75} aria-hidden /> : "Edit profile"}
      </button>
      {open ? (
        <div className="fixed inset-0 z-[90] flex items-end justify-center bg-black/40 md:items-center">
          <button type="button" className="absolute inset-0" aria-label="Close" onClick={close} />
          <form
            onSubmit={onSubmit}
            className="relative z-[1] max-h-[90vh] w-full max-w-lg space-y-4 overflow-y-auto rounded-t-[24px] bg-[var(--bg-elevated)] p-5 md:rounded-[24px]"
          >
            <div className="flex items-center justify-between">
              <h2 className="text-lg font-bold">Edit profile</h2>
              <button type="button" className="text-sm font-semibold text-[var(--tint)]" onClick={close}>
                Cancel
              </button>
            </div>

            <div className="space-y-2 text-sm">
              <span className="font-medium">Avatar</span>
              <div className="flex items-center gap-3">
                <div className="profile-avatar-edit">
                  {shownAvatar ? (
                    // eslint-disable-next-line @next/next/no-img-element
                    <img src={shownAvatar} alt="" />
                  ) : (
                    <span>{(name || "?").slice(0, 1).toUpperCase()}</span>
                  )}
                </div>
                <div className="flex flex-col gap-2">
                  <label className="cursor-pointer text-sm font-semibold text-[var(--tint)]">
                    Upload photo
                    <input
                      type="file"
                      accept="image/*"
                      className="hidden"
                      onChange={(e) => void onAvatarFile(e.target.files?.[0] ?? null)}
                    />
                  </label>
                  {(avatarPath || avatarPreview) && !removeAvatar ? (
                    <button
                      type="button"
                      className="text-left text-xs text-[var(--secondary)]"
                      onClick={() => {
                        setRemoveAvatar(true);
                        setAvatarBlob(null);
                        setAvatarPreview(null);
                      }}
                    >
                      Remove
                    </button>
                  ) : null}
                </div>
              </div>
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
              <span className="font-medium">Banner presets</span>
              <div className="profile-banner-picks">
                {BANNER_PICKS.map((pick) => {
                  const src = backdropUrl(pick.path, "w780");
                  const on = banner === pick.path;
                  return (
                    <button
                      key={pick.path}
                      type="button"
                      className={`profile-banner-pick${on ? " is-on" : ""}`}
                      onClick={() => {
                        setBanner(pick.path);
                        setBannerPoster("");
                        setBannerTitle(pick.title);
                        setBannerMediaType("movie");
                        setBannerTmdbId(null);
                        setStillPaths([]);
                        setStillsMovie(null);
                      }}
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

            <div className="space-y-2 text-sm">
              <span className="font-medium">Banner from a movie</span>
              <input
                className="field w-full"
                value={movieQuery}
                placeholder="Search title…"
                onChange={(e) => setMovieQuery(e.target.value)}
              />
              {movieHits.length > 0 ? (
                <ul className="max-h-40 space-y-1 overflow-auto rounded-xl border border-[var(--separator)] p-1">
                  {movieHits.map((m) => (
                    <li key={m.id}>
                      <button
                        type="button"
                        className="flex w-full items-center gap-2 rounded-lg px-2 py-1.5 text-left hover:bg-[var(--bg-secondary)]"
                        onClick={() => void pickMovieStills(m)}
                      >
                        {posterUrl(m.posterPath, "w185") ? (
                          // eslint-disable-next-line @next/next/no-img-element
                          <img
                            src={posterUrl(m.posterPath, "w185") ?? ""}
                            alt=""
                            className="h-10 w-7 rounded object-cover"
                          />
                        ) : null}
                        <span className="truncate text-sm">{m.title}</span>
                      </button>
                    </li>
                  ))}
                </ul>
              ) : null}
              {stillPaths.length > 0 ? (
                <div className="profile-banner-picks">
                  {stillPaths.map((path) => {
                    const src = backdropUrl(path, "w780") ?? posterUrl(path, "w185");
                    const on = banner === path;
                    return (
                      <button
                        key={path}
                        type="button"
                        className={`profile-banner-pick${on ? " is-on" : ""}`}
                        onClick={() => applyStill(path)}
                        aria-pressed={on}
                      >
                        {/* eslint-disable-next-line @next/next/no-img-element */}
                        {src ? <img src={src} alt="" /> : null}
                      </button>
                    );
                  })}
                </div>
              ) : null}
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
