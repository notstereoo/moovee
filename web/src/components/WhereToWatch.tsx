import type { WatchProvider, WatchProviders } from "@/lib/types";

function logoUrl(path: string | null): string | null {
  if (!path) return null;
  if (path.startsWith("http")) return path;
  const file = path.startsWith("/") ? path : `/${path}`;
  return `https://image.tmdb.org/t/p/w45${file}`;
}

function ProviderRow({ title, list }: { title: string; list: WatchProvider[] }) {
  if (!list.length) return null;
  return (
    <div className="space-y-1.5">
      <p className="text-xs font-semibold text-[var(--secondary)]">{title}</p>
      <div className="provider-row">
        {list.map((provider) => {
          const src = logoUrl(provider.logoPath);
          return src ? (
            // eslint-disable-next-line @next/next/no-img-element
            <img
              key={provider.id}
              src={src}
              alt={provider.name}
              title={provider.name}
              className="provider-logo"
            />
          ) : (
            <span key={provider.id} className="provider-logo provider-fallback" title={provider.name}>
              {provider.name.slice(0, 3)}
            </span>
          );
        })}
      </div>
    </div>
  );
}

export function WhereToWatch({ providers }: { providers: WatchProviders }) {
  const hasAny = providers.stream.length + providers.rent.length + providers.buy.length > 0;
  if (!hasAny) return null;

  return (
    <section className="space-y-3">
      <h2 className="text-[17px] font-semibold">Where to watch</h2>
      <ProviderRow title="Stream" list={providers.stream} />
      <ProviderRow title="Rent" list={providers.rent} />
      <ProviderRow title="Buy" list={providers.buy} />
      <div className="flex items-center gap-3 text-[11px] text-[var(--secondary)]">
        <p>Streaming data by JustWatch</p>
        {providers.link ? (
          <a
            href={providers.link}
            target="_blank"
            rel="noreferrer"
            className="ml-auto text-xs font-semibold text-white"
          >
            All options
          </a>
        ) : null}
      </div>
    </section>
  );
}
