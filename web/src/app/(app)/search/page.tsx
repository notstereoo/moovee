import { SearchPanel, type SearchScope } from "@/components/SearchPanel";

function scopeOf(value: string | undefined): SearchScope {
  if (value === "series" || value === "tv") return "series";
  if (value === "people" || value === "person") return "people";
  if (value === "collections" || value === "collection") return "collections";
  if (value === "users" || value === "user") return "users";
  return "movies";
}

export default async function SearchPage({
  searchParams,
}: {
  searchParams: Promise<{ q?: string; scope?: string; kind?: string }>;
}) {
  const params = await searchParams;
  const scope = scopeOf(params.scope ?? (params.kind === "tv" ? "series" : params.kind));
  return <SearchPanel query={params.q ?? ""} scope={scope} />;
}
