import { redirect } from "next/navigation";

/** Поиск на iOS живёт во вкладке Home — редиректим туда. */
export default async function SearchPage({
  searchParams,
}: {
  searchParams: Promise<{ q?: string; kind?: string }>;
}) {
  const params = await searchParams;
  const qs = new URLSearchParams();
  if (params.q) qs.set("q", params.q);
  if (params.kind === "tv") qs.set("kind", "tv");
  redirect(`/home${qs.toString() ? `?${qs}` : ""}`);
}
