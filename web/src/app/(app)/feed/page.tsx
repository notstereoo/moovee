import Link from "next/link";
import { CollectionCard } from "@/components/CollectionCard";
import { ComposePostButton } from "@/components/ComposePostButton";
import { FeedPostCard } from "@/components/FeedPostCard";
import { getAuthedClient } from "@/lib/auth";
import { DEMO_MODE, demoCollections, demoItems, demoMovies, demoProfile, demoReviews } from "@/lib/demo";
import { posterUrl } from "@/lib/media";
import { feedDiscover, feedFollowing } from "@/lib/posts";

export default async function FeedPage({
  searchParams,
}: {
  searchParams: Promise<{ tab?: string }>;
}) {
  const params = await searchParams;
  const discover = params.tab === "discover";

  let viewerId: string | null = null;
  let posts = [] as Awaited<ReturnType<typeof feedFollowing>>;
  let feedError: string | null = null;

  if (!DEMO_MODE) {
    const { supabase, user } = await getAuthedClient();
    viewerId = user?.id ?? null;
    if (user) {
      try {
        posts = discover
          ? await feedDiscover(supabase, user.id)
          : await feedFollowing(supabase, user.id);
      } catch (err) {
        feedError = err instanceof Error ? err.message : "Could not load feed";
        console.error("[feed]", err);
      }
    }
  }

  const inception = demoMovies.find((m) => m.id === 27205);
  const fightClub = demoMovies.find((m) => m.id === 550);

  return (
    <div>
      <header className="soft-top page-head">
        <div className="shell page-head-inner">
          <div className="page-head-lead">
            <p className="desktop-only eyebrow">Social</p>
            <h1 className="page-title">Feed</h1>
          </div>
          <div className="segmented page-head-seg">
            <Link href="/feed" className={!discover ? "active" : undefined}>
              Following
            </Link>
            <Link href="/feed?tab=discover" className={discover ? "active" : undefined}>
              Discover
            </Link>
          </div>
        </div>
      </header>

      <div className="shell py-4 md:py-2">
        <div className="feed-layout">
          <div className="min-w-0 space-y-5">
            {!DEMO_MODE && viewerId ? (
              <div className="compose-bar">
                <p className="compose-bar-hint">Share a review or collection</p>
                <ComposePostButton />
              </div>
            ) : null}
            {DEMO_MODE ? (
              <>
                <article className="rounded-[24px] bg-[var(--bg-elevated)] p-4 md:border md:border-[var(--separator)] md:p-5 md:shadow-sm">
                  <div className="mb-3 flex items-center gap-3">
                    <div className="grid h-10 w-10 place-items-center rounded-full bg-[#ff2d55]/20 text-sm font-bold text-[#ff2d55]">
                      D
                    </div>
                    <div>
                      <p className="text-sm font-semibold">{demoProfile.display_name}</p>
                      <p className="text-xs text-[var(--secondary)]">
                        @{demoProfile.username} · Rated 9 of 10
                      </p>
                    </div>
                  </div>
                  <p className="mb-3 text-[15px] leading-relaxed">{demoReviews[0]?.body}</p>
                  <Link
                    href={`/title/${inception?.id ?? 27205}`}
                    className="flex gap-3 rounded-[12px] bg-[var(--bg)] p-2"
                  >
                    {/* eslint-disable-next-line @next/next/no-img-element */}
                    <img
                      src={posterUrl(inception?.posterPath, "w185") ?? ""}
                      alt=""
                      className="h-[72px] w-12 rounded-[8px] object-cover"
                    />
                    <div className="min-w-0 self-center">
                      <p className="truncate text-sm font-semibold">{inception?.title ?? "Inception"}</p>
                      <p className="text-xs text-[var(--secondary)]">2010</p>
                    </div>
                  </Link>
                </article>

                <article className="rounded-[24px] bg-[var(--bg-elevated)] p-4 md:border md:border-[var(--separator)] md:p-5 md:shadow-sm">
                  <div className="mb-3 flex items-center gap-3">
                    <div className="grid h-10 w-10 place-items-center rounded-full bg-[#007aff]/18 text-sm font-bold text-[#007aff]">
                      C
                    </div>
                    <div>
                      <p className="text-sm font-semibold">Cinephile</p>
                      <p className="text-xs text-[var(--secondary)]">@cinephile · Reviewed</p>
                    </div>
                  </div>
                  <p className="mb-3 text-[15px] leading-relaxed">{demoReviews[2]?.body}</p>
                  <Link
                    href={`/title/${fightClub?.id ?? 550}`}
                    className="flex gap-3 rounded-[12px] bg-[var(--bg)] p-2"
                  >
                    {/* eslint-disable-next-line @next/next/no-img-element */}
                    <img
                      src={posterUrl(fightClub?.posterPath, "w185") ?? ""}
                      alt=""
                      className="h-[72px] w-12 rounded-[8px] object-cover"
                    />
                    <div className="min-w-0 self-center">
                      <p className="truncate text-sm font-semibold">{fightClub?.title ?? "Fight Club"}</p>
                      <p className="text-xs text-[var(--secondary)]">1999</p>
                    </div>
                  </Link>
                </article>

                <div className="space-y-3">
                  <p className="text-sm font-semibold text-[var(--secondary)]">Published a collection</p>
                  {demoCollections
                    .filter((c) => !c.is_watch_later && !c.is_watched)
                    .map((c, i) => (
                      <CollectionCard
                        key={c.id}
                        collection={c}
                        mirrored={i % 2 === 1}
                        count={demoItems[c.id]?.length ?? 0}
                        saves={12}
                        posters={(demoItems[c.id] ?? []).map((x) => x.media?.poster_path ?? null)}
                      />
                    ))}
                </div>
              </>
            ) : feedError ? (
              <div className="feed-empty">
                <p className="feed-empty-title">Couldn’t load the feed</p>
                <p className="feed-empty-text">{feedError}</p>
              </div>
            ) : posts.length === 0 ? (
              <div className="feed-empty">
                <p className="feed-empty-title">
                  {discover ? "No posts to discover" : "Nothing here yet"}
                </p>
                <p className="feed-empty-text">
                  {discover
                    ? "When other people publish reviews and collections, they’ll show up here."
                    : "Write a review or share a collection — your posts appear here. Follow people to see theirs too."}
                </p>
                {viewerId ? (
                  <ComposePostButton label="Write a post" className="btn-new-collection feed-empty-cta" />
                ) : null}
              </div>
            ) : (
              posts.map((post) => (
                <FeedPostCard key={post.id} post={post} viewerId={viewerId} />
              ))
            )}
          </div>

          <aside className="desktop-only space-y-4">
            <div className="panel sticky top-20 p-5">
              <h2 className="title3">Discover people</h2>
              <p className="mt-2 text-sm leading-relaxed text-[var(--secondary)]">
                Follow friends to fill this feed with ratings, reviews and collections. Use Search
                on Home or open someone&apos;s profile from a post.
              </p>
            </div>
            <div className="panel p-5">
              <h2 className="title3">Trending titles</h2>
              <ul className="mt-3 space-y-2.5 text-sm">
                {[27205, 550, 157336].map((id) => {
                  const m = demoMovies.find((x) => x.id === id);
                  if (!m) return null;
                  return (
                    <li key={id}>
                      <Link href={`/title/${id}`} className="font-medium hover:text-[var(--tint)]">
                        {m.title}
                      </Link>
                    </li>
                  );
                })}
              </ul>
            </div>
          </aside>
        </div>
      </div>
    </div>
  );
}
