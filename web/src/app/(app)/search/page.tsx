import { redirect } from "next/navigation";

/** Поиск живёт на Home (как раньше) — scopes people/collections тоже уходят туда через q. */
export default async function SearchPage({
  searchParams,
}: {
  searchParams: Promise<{ q?: string; kind?: string; scope?: string }>;
}) {
  const params = await searchParams;
  const qs = new URLSearchParams();
  if (params.q) qs.set("q", params.q);
  if (params.kind === "tv" || params.scope === "series") qs.set("kind", "tv");
  redirect(`/home${qs.toString() ? `?${qs}` : ""}`);
}
