import Link from "next/link";
import { CollectionCard } from "@/components/CollectionCard";
import { PosterFan } from "@/components/PosterFan";
import { listMyCollections } from "@/lib/collections";
import { DEMO_MODE, demoCollections, demoItems, demoMovies, demoProfile } from "@/lib/demo";
import { backdropUrl } from "@/lib/media";
import { themeForId } from "@/lib/themes";
import { createClient } from "@/lib/supabase/server";

export default async function ProfilePage({
  searchParams,
}: {
  searchParams: Promise<{ section?: string }>;
}) {
  const params = await searchParams;
  const section =
    params.section === "posts" || params.section === "saved" || params.section === "watchlater"
      ? params.section
      : "collections";

  let name = demoProfile.display_name;
  let username = demoProfile.username;
  let bio = demoProfile.bio;
  let banner = demoProfile.banner_backdrop;
  let followers = 12;
  let following = 8;
  let saves = 18;
  let collections = demoCollections.filter((c) => !c.is_watch_later && !c.is_watched);
  let watchLater = demoCollections.find((c) => c.is_watch_later);

  if (!DEMO_MODE) {
    const supabase = await createClient();
    const {
      data: { user },
    } = await supabase.auth.getUser();
    if (!user) return null;
    const { data: profile } = await supabase.from("profiles").select("*").eq("id", user.id).single();
    name = profile?.display_name || profile?.username || "";
    username = profile?.username || "";
    bio = profile?.bio || "";
    banner = profile?.banner_backdrop || "";
    const all = await listMyCollections(supabase, user.id);
    collections = all.filter((c) => !c.is_watch_later && !c.is_watched);
    watchLater = all.find((c) => c.is_watch_later);
    const [{ count: f1 }, { count: f2 }] = await Promise.all([
      supabase.from("follows").select("*", { count: "exact", head: true }).eq("followee_id", user.id),
      supabase.from("follows").select("*", { count: "exact", head: true }).eq("follower_id", user.id),
    ]);
    followers = f1 ?? 0;
    following = f2 ?? 0;
  }

  const favTheme = themeForId("ember", username);
  const favPosters = demoMovies.slice(0, 5).map((m) => m.posterPath);
  const bannerSrc = backdropUrl(banner);

  return (
    <div>
      <div
        className="relative overflow-hidden bg-[#1c1c1e]"
        style={{ height: "var(--banner-h)" }}
      >
        {bannerSrc ? (
          // eslint-disable-next-line @next/next/no-img-element
          <img src={bannerSrc} alt="" className="absolute inset-0 h-full w-full object-cover" />
        ) : null}
        <div className="absolute inset-0 bg-[linear-gradient(180deg,transparent_40%,rgba(232,235,240,0.55)_78%,var(--bg)_100%)]" />
      </div>

      <div className="shell relative -mt-[72px] pb-10 md:-mt-[100px]">
        <div className="profile-layout">
          <div className="space-y-6">
            <div className="space-y-3 md:rounded-[24px] md:border md:border-[var(--separator)] md:bg-[var(--bg-elevated)] md:p-6 md:shadow-sm">
              <div
                className="grid place-items-center rounded-full border-4 border-[var(--bg)] bg-[#ff2d55]/22 text-3xl font-bold text-[#ff2d55] md:border-[var(--bg-elevated)]"
                style={{ width: "var(--avatar)", height: "var(--avatar)" }}
              >
                {(name || username || "?").slice(0, 1).toUpperCase()}
              </div>
              <div>
                <h1 className="text-[22px] font-bold tracking-[-0.02em] md:text-[28px]">{name}</h1>
                <p className="text-[15px] text-[var(--secondary)]">@{username}</p>
              </div>
              {bio ? <p className="max-w-xl text-[15px] leading-relaxed text-[var(--secondary)]">{bio}</p> : null}
              <div className="flex flex-wrap gap-2">
                {[
                  ["Followers", followers],
                  ["Following", following],
                  ["Saves", saves],
                ].map(([label, value]) => (
                  <span
                    key={String(label)}
                    className="rounded-full border border-[color-mix(in_oklab,var(--label)_22%,transparent)] bg-[var(--bg-elevated)] px-[10px] py-1.5 text-xs"
                  >
                    <strong>{value}</strong> {label}
                  </span>
                ))}
              </div>
            </div>

            <div
              className="relative overflow-hidden rounded-[28px] p-4 shadow-[0_14px_28px_rgba(0,0,0,0.12)]"
              style={{
                ["--c1" as string]: favTheme.c1,
                ["--c2" as string]: favTheme.c2,
                height: "var(--card-h)",
              }}
            >
              <span className="theme-blob" aria-hidden />
              <div className="relative z-[1] flex h-full items-center gap-4">
                <PosterFan paths={favPosters} title="Favorites" mainWidth={72} />
                <div className="min-w-0 text-[#1c1c1e]">
                  <div className="flex items-baseline gap-2">
                    <h2 className="title3">Favorites</h2>
                    <span className="text-[var(--pink)]" aria-hidden>
                      ❤
                    </span>
                  </div>
                  <p className="mt-1 text-xs font-medium text-black/55">
                    {favPosters.length} films · 0 people
                  </p>
                </div>
              </div>
            </div>

            <div className="segmented md:max-w-xl">
              {(
                [
                  ["collections", "Collections"],
                  ["posts", "Posts"],
                  ["saved", "Saved"],
                  ["watchlater", "Watch later"],
                ] as const
              ).map(([id, label]) => (
                <Link
                  key={id}
                  href={`/profile?section=${id}`}
                  className={section === id ? "active" : undefined}
                >
                  {label}
                </Link>
              ))}
            </div>

            {section === "collections" ? (
              <div className="cards-stack">
                {collections.map((c, i) => (
                  <CollectionCard
                    key={c.id}
                    collection={c}
                    mirrored={i % 2 === 1}
                    count={DEMO_MODE ? demoItems[c.id]?.length ?? 0 : 0}
                    saves={i * 4 + 1}
                    posters={
                      DEMO_MODE
                        ? (demoItems[c.id] ?? []).map((x) => x.media?.poster_path ?? null)
                        : [c.cover_poster_path]
                    }
                  />
                ))}
              </div>
            ) : null}

            {section === "posts" ? (
              <p className="py-8 text-center text-[var(--secondary)]">Nothing here yet</p>
            ) : null}

            {section === "saved" ? (
              <p className="py-8 text-center text-[15px] text-[var(--secondary)]">
                Collections you save from other people will appear here.
              </p>
            ) : null}

            {section === "watchlater" ? (
              watchLater ? (
                <Link href={`/collections/${watchLater.id}`} className="font-semibold text-[var(--tint)]">
                  Open Watch later ›
                </Link>
              ) : (
                <p className="py-8 text-center text-[15px] text-[var(--secondary)]">
                  Movies you save for later will appear here.
                </p>
              )
            ) : null}
          </div>

          <aside className="desktop-only space-y-4 pt-2">
            <div className="panel p-5">
              <h2 className="title3">About</h2>
              <p className="mt-2 text-sm leading-relaxed text-[var(--secondary)]">
                Favorites, collections, saved boards and watch later — same profile model as iOS.
              </p>
            </div>
            <div className="panel p-5">
              <h2 className="title3">Stats</h2>
              <ul className="mt-3 space-y-2 text-sm text-[var(--secondary)]">
                <li>
                  <strong className="text-[var(--label)]">{collections.length}</strong> collections
                </li>
                <li>
                  <strong className="text-[var(--label)]">{favPosters.length}</strong> favorites
                </li>
              </ul>
            </div>
          </aside>
        </div>
      </div>
    </div>
  );
}
