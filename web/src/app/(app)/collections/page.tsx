import Link from "next/link";
import { CollectionCard } from "@/components/CollectionCard";
import { CreateCollectionForm } from "@/components/CreateCollectionForm";
import { Poster } from "@/components/Poster";
import { SaveCollectionButton } from "@/components/SaveCollectionButton";
import { SaveButton } from "@/components/SaveToCollection";
import {
  backfillSaved,
  collectionCardStats,
  ensureSystemCollections,
  getCollectionItems,
  itemMovie,
  listMyCollections,
  type CollectionCardStats,
} from "@/lib/collections";
import { allCuratedCollections, getCuratedEntry } from "@/lib/curated";
import { DEMO_MODE, demoCollections, demoItems, demoMovieById } from "@/lib/demo";
import { getAuthedClient } from "@/lib/auth";
import { listCommunityCollections, listSavedCollections } from "@/lib/social";
import type { Collection, CollectionItem } from "@/lib/types";

// «discover» — не вкладка: туда ведёт ссылка с главной.
const TABS = [
  { id: "mine", label: "My collections" },
  { id: "collections", label: "Saved collections" },
  { id: "saved", label: "Saved" },
  { id: "watched", label: "Watched" },
] as const;

export default async function CollectionsPage({
  searchParams,
}: {
  searchParams: Promise<{ tab?: string; kind?: string }>;
}) {
  const params = await searchParams;
  const tab =
    params.tab === "discover"
      ? "discover"
      : (TABS.find((t) => t.id === params.tab)?.id ?? "mine");
  const series = params.kind === "tv";

  let viewerId: string | null = null;
  let collections = demoCollections;
  let saved: Collection[] = [];
  let community: Collection[] = [];
  let movieItems: CollectionItem[] = [];
  let savedIds = new Set<string>();
  let statsById: Record<string, CollectionCardStats> = {};

  if (!DEMO_MODE) {
    const { supabase, user } = await getAuthedClient();
    viewerId = user?.id ?? null;
    if (user) {
      if (tab === "mine") {
        await ensureSystemCollections(supabase, user.id);
        collections = await listMyCollections(supabase, user.id);
        statsById = await collectionCardStats(
          supabase,
          collections.filter((c) => !c.is_watch_later && !c.is_watched),
        );
      } else if (tab === "collections") {
        saved = await listSavedCollections(supabase, user.id).catch(() => []);
        statsById = await collectionCardStats(supabase, saved);
      } else if (tab === "saved" || tab === "watched") {
        await ensureSystemCollections(supabase, user.id);
        if (tab === "saved") await backfillSaved(supabase, user.id).catch(() => {});
        const list = (await listMyCollections(supabase, user.id)).find((c) =>
          tab === "saved" ? c.is_watch_later : c.is_watched,
        );
        if (list) movieItems = await getCollectionItems(supabase, list.id);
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
    const system = demoCollections.find((c) =>
      tab === "saved" ? c.is_watch_later : tab === "watched" ? c.is_watched : false,
    );
    movieItems = system ? (demoItems[system.id] ?? []) : [];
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

  const mine = collections.filter((c) => !c.is_watch_later && !c.is_watched);
  // Новые сверху, как в приложении.
  const movies = [...movieItems]
    .sort((a, b) => (b.added_at ?? "").localeCompare(a.added_at ?? ""))
    .map((item) => {
      const movie = itemMovie(item);
      return demoMovieById(movie.id) ?? movie;
    });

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
          <nav className="segmented collections-seg" aria-label="Collections sections">
            {TABS.map((t) => (
              <Link
                key={t.id}
                href={t.id === "mine" ? "/collections" : `/collections?tab=${t.id}`}
                className={tab === t.id ? "active" : undefined}
              >
                {t.label}
              </Link>
            ))}
          </nav>
        </div>
      </header>

      <div className="shell space-y-[18px] py-4 md:py-2">
        {tab === "mine" ? (
          <>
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

        {tab === "saved" || tab === "watched" ? (
          movies.length === 0 ? (
            <p className="py-10 text-center text-[var(--secondary)]">
              {tab === "saved" ? "Movies you save" : "Movies you have already seen"}
            </p>
          ) : (
            <div className="grid grid-cols-3 gap-2.5 md:grid-cols-6 md:gap-4">
              {movies.map((movie) => (
                <Poster
                  key={movie.id}
                  movie={movie}
                  wide
                  saveSlot={<SaveButton movie={movie} className="save-chip" />}
                />
              ))}
            </div>
          )
        ) : null}

        {tab === "collections" ? (
          saved.length === 0 && !DEMO_MODE ? (
            <p className="py-10 text-center text-[var(--secondary)]">No saved collections</p>
          ) : (
            <div className="cards-stack">
              {(DEMO_MODE ? demoCollections.filter((c) => !c.is_watch_later && !c.is_watched) : saved).map((c, i) => (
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
