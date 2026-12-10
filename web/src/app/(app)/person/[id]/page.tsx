import Link from "next/link";
import { notFound } from "next/navigation";
import { FavoritePersonButton } from "@/components/FavoritePersonButton";
import { Poster } from "@/components/Poster";
import { DEMO_MODE } from "@/lib/demo";
import { listFavoritePeople, upsertPerson } from "@/lib/favorites";
import { profileUrl } from "@/lib/media";
import { createClient } from "@/lib/supabase/server";
import { personCredits, personDetails } from "@/lib/tmdb";

export default async function PersonPage({ params }: { params: Promise<{ id: string }> }) {
  const { id: raw } = await params;
  const id = Number(raw);
  if (!Number.isFinite(id) || id <= 0) notFound();

  let person;
  try {
    person = await personDetails(id);
  } catch {
    notFound();
  }

  const filmography = await personCredits(id).catch(() => []);
  let viewerId: string | null = null;
  let isFav = false;
  const asDirector = (person.knownForDepartment ?? "").toLowerCase().includes("direct");

  if (!DEMO_MODE) {
    const supabase = await createClient();
    const {
      data: { user },
    } = await supabase.auth.getUser();
    viewerId = user?.id ?? null;
    if (user) {
      await upsertPerson(supabase, {
        id: person.id,
        name: person.name,
        profilePath: person.profilePath,
        knownForDepartment: person.knownForDepartment,
      }).catch(() => undefined);
      const people = await listFavoritePeople(
        supabase,
        user.id,
        asDirector ? "directors" : "actors",
      ).catch(() => []);
      isFav = people.some((p) => p.personId === person.id);
    }
  }

  const photo = profileUrl(person.profilePath, "h632");

  return (
    <div className="shell space-y-8 py-6 pb-16">
      <div className="flex flex-col items-center gap-5 md:flex-row md:items-start">
        <div className="h-[180px] w-[180px] overflow-hidden rounded-full bg-[var(--bg-secondary)] shadow-lg">
          {photo ? (
            // eslint-disable-next-line @next/next/no-img-element
            <img src={photo} alt="" className="h-full w-full object-cover" />
          ) : (
            <div className="grid h-full place-items-center text-4xl font-bold text-[var(--secondary)]">
              {person.name.slice(0, 1)}
            </div>
          )}
        </div>
        <div className="min-w-0 flex-1 space-y-3 text-center md:text-left">
          <h1 className="text-[28px] font-bold tracking-tight md:text-[36px]">{person.name}</h1>
          {person.knownForDepartment ? (
            <p className="text-sm text-[var(--secondary)]">{person.knownForDepartment}</p>
          ) : null}
          {[person.birthday, person.placeOfBirth].filter(Boolean).length ? (
            <p className="text-sm text-[var(--secondary)]">
              {[person.birthday, person.placeOfBirth].filter(Boolean).join(" · ")}
            </p>
          ) : null}
          {viewerId ? (
            <FavoritePersonButton
              viewerId={viewerId}
              person={{
                id: person.id,
                name: person.name,
                profilePath: person.profilePath,
                knownForDepartment: person.knownForDepartment,
              }}
              asDirector={asDirector}
              initiallyFavorite={isFav}
            />
          ) : null}
        </div>
      </div>

      {person.biography ? (
        <section className="space-y-2">
          <h2 className="text-[17px] font-semibold">Biography</h2>
          <p className="max-w-3xl whitespace-pre-line text-[15px] leading-relaxed text-[var(--secondary)]">
            {person.biography}
          </p>
        </section>
      ) : null}

      <section className="space-y-3">
        <h2 className="text-[17px] font-semibold">Known for</h2>
        {filmography.length === 0 ? (
          <p className="text-sm text-[var(--secondary)]">No titles</p>
        ) : (
          <div className="grid grid-cols-3 gap-2.5 md:grid-cols-6 md:gap-4">
            {filmography.map((m) => (
              <Link key={m.id} href={`/title/${m.id}`} className="min-w-0">
                <Poster movie={m} />
                <p className="mt-1.5 truncate text-xs font-medium">{m.title}</p>
              </Link>
            ))}
          </div>
        )}
      </section>
    </div>
  );
}
