import Link from "next/link";
import { CollectionCard } from "@/components/CollectionCard";
import { CreateCollectionForm } from "@/components/CreateCollectionForm";
import { PosterFan } from "@/components/PosterFan";
import { listMyCollections } from "@/lib/collections";
import { DEMO_MODE, demoCollections, demoItems } from "@/lib/demo";
import { createClient } from "@/lib/supabase/server";

export default async function CollectionsPage({
  searchParams,
}: {
  searchParams: Promise<{ tab?: string }>;
}) {
  const params = await searchParams;
  const tab = params.tab === "saved" || params.tab === "discover" ? params.tab : "mine";

  const collections = DEMO_MODE
    ? demoCollections
    : await (async () => {
        const supabase = await createClient();
        const {
          data: { user },
        } = await supabase.auth.getUser();
        if (!user) return [];
        return listMyCollections(supabase, user.id);
      })();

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
                  paths={(demoItems[watchLater.id] ?? []).map((i) => i.media?.poster_path)}
                />
              ) : null}
              {watched ? (
                <SystemBlock
                  href={`/collections/${watched.id}`}
                  title="Watched"
                  empty="Movies you have already seen"
                  paths={(demoItems[watched.id] ?? []).map((i) => i.media?.poster_path)}
                />
              ) : null}
            </div>

            {mine.length === 0 ? (
              <p className="py-8 text-center text-[var(--secondary)]">No collections yet</p>
            ) : (
              <div className="cards-stack">
                {mine.map((c, i) => (
                  <CollectionCard
                    key={c.id}
                    collection={c}
                    mirrored={i % 2 === 1}
                    count={DEMO_MODE ? demoItems[c.id]?.length ?? 0 : 0}
                    saves={i * 3 + 2}
                    posters={
                      DEMO_MODE
                        ? (demoItems[c.id] ?? []).map((x) => x.media?.poster_path ?? null)
                        : [c.cover_poster_path]
                    }
                  />
                ))}
              </div>
            )}
          </>
        ) : null}

        {tab === "saved" ? (
          <p className="py-10 text-center text-[var(--secondary)]">No saved collections</p>
        ) : null}

        {tab === "discover" ? (
          <p className="py-10 text-center text-[var(--secondary)]">Nothing to show yet</p>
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
        <PosterFan paths={paths} title={title} mainWidth={72} />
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
