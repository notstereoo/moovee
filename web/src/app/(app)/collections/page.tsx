import Link from "next/link";
import { CollectionCard } from "@/components/CollectionCard";
import { CreateCollectionForm } from "@/components/CreateCollectionForm";
import { PosterFan } from "@/components/PosterFan";
import { SaveCollectionButton } from "@/components/SaveCollectionButton";
import {
  collectionCardStats,
  ensureSystemCollections,
  getCollectionItems,
  listMyCollections,
  type CollectionCardStats,
} from "@/lib/collections";
import { allCuratedCollections, getCuratedEntry } from "@/lib/curated";
import { DEMO_MODE, demoCollections, demoItems } from "@/lib/demo";
import { getAuthedClient } from "@/lib/auth";
import { listCommunityCollections, listSavedCollections } from "@/lib/social";
import type { Collection } from "@/lib/types";

export default async function CollectionsPage({
  searchParams,
}: {
  searchParams: Promise<{ tab?: string; kind?: string }>;
}) {
  const params = await searchParams;
  const tab = params.tab === "saved" || params.tab === "discover" ? params.tab : "mine";
  const series = params.kind === "tv";

  let viewerId: string | null = null;
  let collections = demoCollections;
  let saved: Collection[] = [];
  let community: Collection[] = [];
  let systemPosters: Record<string, (string | null)[]> = {};
  let savedIds = new Set<string>();
  let statsById: Record<string, CollectionCardStats> = {};

  if (!DEMO_MODE) {
    const { supabase, user } = await getAuthedClient();
    viewerId = user?.id ?? null;
    if (user) {
      if (tab === "mine") {
        await ensureSystemCollections(supabase, user.id);
        collections = await listMyCollections(supabase, user.id);
        const system = collections.filter((c) => c.is_watch_later || c.is_watched);
        const mineOnly = collections.filter((c) => !c.is_watch_later && !c.is_watched);
        await Promise.all([
          ...system.map(async (c) => {
            const items = await getCollectionItems(supabase, c.id).catch(() => []);
            systemPosters[c.id] = items
              .map((i) => i.media?.poster_path ?? null)
              .filter(Boolean)
              .slice(0, 5);
          }),
          collectionCardStats(supabase, mineOnly).then((s) => {
            statsById = s;
          }),
        ]);
      } else if (tab === "saved") {
        saved = await listSavedCollections(supabase, user.id).catch(() => []);
        statsById = await collectionCardStats(supabase, saved);
      } else {
        community = await listCommunityCollections(supabase, user.id).catch(() => []);
        statsById = await collectionCardStats(supabase, community);
        if (community.length > 0) {
          const { data } = await supabase
            .from("saved_collections")
            .select("collection_id")
            .eq("user_id", user.id)
            .in(
              "collection_id",
              community.map((c) => c.id),
            );
          savedIds = new Set((data ?? []).map((r) => r.collection_id as string));
        }
      }
    }
  } else {
    systemPosters = Object.fromEntries(
      demoCollections
        .filter((c) => c.is_watch_later || c.is_watched)
        .map((c) => [c.id, (demoItems[c.id] ?? []).map((x) => x.media?.poster_path ?? null)]),
    );
    statsById = Object.fromEntries(
      demoCollections.map((c) => [
        c.id,
        {
          count: (demoItems[c.id] ?? []).length,
          saves: 3,
          posters: (demoItems[c.id] ?? []).map((x) => x.media?.poster_path ?? null),
        },
      ]),
    );
  }

  const watchLater = collections.find((c) => c.is_watch_later);
  const watched = collections.find((c) => c.is_watched);
  const mine = collections.filter((c) => !c.is_watch_later && !c.is_watched);

  return (
    <div>
      <header className="soft-top page-head">
        <div className="shell page-head-inner">
          <div className="page-head-lead">
            <p className="desktop-only eyebrow">Library</p>
            <h1 className="page-title">Collections</h1>
          </div>
          {!DEMO_MODE ? <CreateCollectionForm /> : null}
        </div>
        <div className="shell page-head-tabs">
          <div className="segmented page-head-seg">
            <Link href="/collections" className={tab === "mine" ? "active" : undefined}>
              Mine
            </Link>
            <Link href="/collections?tab=saved" className={tab === "saved" ? "active" : undefined}>
              Saved
            </Link>
            <Link
              href="/collections?tab=discover"
              className={tab === "discover" ? "active" : undefined}
            >
              Discover
            </Link>
          </div>
        </div>
      </header>

      <div className="shell space-y-[18px] py-4 md:py-2">
        {tab === "mine" ? (
          <>
            <div className="grid gap-3 md:grid-cols-2 md:gap-4">
              {watchLater ? (
                <SystemBlock
                  href={`/collections/${watchLater.id}`}
                  title="Watch later"
                  empty="Movies you save for later"
                  paths={
                    DEMO_MODE
                      ? (demoItems[watchLater.id] ?? []).map((i) => i.media?.poster_path)
                      : systemPosters[watchLater.id] ?? [watchLater.cover_poster_path]
                  }
                />
              ) : null}
              {watched ? (
                <SystemBlock
                  href={`/collections/${watched.id}`}
                  title="Watched"
                  empty="Movies you have already seen"
                  paths={
                    DEMO_MODE
                      ? (demoItems[watched.id] ?? []).map((i) => i.media?.poster_path)
                      : systemPosters[watched.id] ?? [watched.cover_poster_path]
                  }
                />
              ) : null}
            </div>

            {mine.length === 0 ? (
              <p className="py-8 text-center text-[var(--secondary)]">
                No collections yet — tap <strong>New collection</strong> above
              </p>
            ) : (
              <div className="cards-stack">
                {mine.map((c, i) => (
                  <CollectionCard
                    key={c.id}
                    collection={c}
                    mirrored={i % 2 === 1}
                    count={statsById[c.id]?.count ?? 0}
                    saves={statsById[c.id]?.saves ?? 0}
                    posters={statsById[c.id]?.posters ?? [c.cover_poster_path]}
                  />
                ))}
              </div>
            )}
          </>
        ) : null}

        {tab === "saved" ? (
          saved.length === 0 && !DEMO_MODE ? (
            <p className="py-10 text-center text-[var(--secondary)]">No saved collections</p>
          ) : (
            <div className="cards-stack">
              {(DEMO_MODE ? demoCollections.slice(0, 2) : saved).map((c, i) => (
                <CollectionCard
                  key={c.id}
                  collection={c}
                  mirrored={i % 2 === 1}
                  count={statsById[c.id]?.count ?? (demoItems[c.id]?.length ?? 0)}
                  saves={statsById[c.id]?.saves ?? 0}
                  posters={
                    statsById[c.id]?.posters ??
                    (DEMO_MODE
                      ? (demoItems[c.id] ?? []).map((x) => x.media?.poster_path ?? null)
                      : [c.cover_poster_path])
                  }
                  showsSave
                  isSaved
                />
              ))}
            </div>
          )
        ) : null}

        {tab === "discover" ? (
          (() => {
            const curated = allCuratedCollections(series);
            const communityCards = DEMO_MODE
              ? demoCollections.filter((c) => !c.is_watch_later && !c.is_watched)
              : community;
            if (curated.length === 0 && communityCards.length === 0) {
              return <p className="py-10 text-center text-[var(--secondary)]">Nothing to show yet</p>;
            }
            return (
              <>
                <div className="segmented home-seg self-start">
                  <Link
                    href="/collections?tab=discover"
                    className={!series ? "active" : undefined}
                  >
                    Movies
                  </Link>
                  <Link
                    href="/collections?tab=discover&kind=tv"
                    className={series ? "active" : undefined}
                  >
                    Series
                  </Link>
                </div>
                <div className="cards-stack">
                  {curated.map((c, i) => {
                    const entry = getCuratedEntry(c.id);
                    return (
                      <CollectionCard
                        key={c.id}
                        collection={c}
                        mirrored={i % 2 === 1}
                        count={entry?.items.length ?? 0}
                        posters={(entry?.items ?? []).map((x) => x.poster ?? null)}
                      />
                    );
                  })}
                  {communityCards.map((c, i) => (
                    <div key={c.id} className="relative">
                      <CollectionCard
                        collection={c}
                        mirrored={(curated.length + i) % 2 === 1}
                        count={statsById[c.id]?.count ?? 0}
                        saves={statsById[c.id]?.saves ?? 0}
                        posters={statsById[c.id]?.posters ?? [c.cover_poster_path]}
                        showsSave={!DEMO_MODE}
                        isSaved={savedIds.has(c.id)}
                      />
                      {viewerId && c.owner_id !== viewerId ? (
                        <div
                          className={`absolute top-3 z-[3] ${(curated.length + i) % 2 === 1 ? "left-3" : "right-3"}`}
                        >
                          <SaveCollectionButton
                            collectionId={c.id}
                            viewerId={viewerId}
                            initiallySaved={savedIds.has(c.id)}
                          />
                        </div>
                      ) : null}
                    </div>
                  ))}
                </div>
              </>
            );
          })()
        ) : null}
      </div>
    </div>
  );
}

function SystemBlock({
  href,
  title,
  empty,
  paths,
}: {
  href: string;
  title: string;
  empty: string;
  paths: (string | null | undefined)[];
}) {
  const has = paths.filter(Boolean).length > 0;
  return (
    <Link href={href} className="system-block">
      {has ? (
        <PosterFan paths={paths} title={title} mainWidth={72} glow />
      ) : (
        <div
          className="grid place-items-center rounded-[12px] bg-[var(--bg-secondary)] text-[var(--secondary)]"
          style={{ width: 72, height: 108 }}
        >
          ···
        </div>
      )}
      <div className="min-w-0 flex-1">
        <div className="row-title">
          <h2 className="title3">{title}</h2>
          <span className="chev">›</span>
        </div>
        <p className="mt-1 text-[13px] text-[var(--secondary)]">
          {has ? `${paths.filter(Boolean).length} films` : empty}
        </p>
      </div>
    </Link>
  );
}
