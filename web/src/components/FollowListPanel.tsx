import Link from "next/link";
import { avatarPublicUrl, profileUrl } from "@/lib/media";
import type { Profile } from "@/lib/types";

export type FollowedPerson = {
  personId: number;
  name: string;
  profilePath: string | null;
  department: string | null;
};

export function FollowListPanel({
  title,
  backHref,
  backLabel = "Profile",
  users,
  actors = [],
  directors = [],
  showPeopleGroups = false,
  group = "users",
  basePath,
}: {
  title: string;
  backHref: string;
  backLabel?: string;
  users: Profile[];
  actors?: FollowedPerson[];
  directors?: FollowedPerson[];
  showPeopleGroups?: boolean;
  group?: "users" | "actors" | "directors";
  basePath: string;
}) {
  const emptyUsers =
    title.toLowerCase().includes("follower") ? "No followers yet" : "Not following anyone yet";

  return (
    <div className="shell space-y-4 py-6">
      <Link href={backHref} className="text-sm font-semibold text-[var(--tint)]">
        ‹ {backLabel}
      </Link>
      <h1 className="text-2xl font-bold">{title}</h1>

      {showPeopleGroups ? (
        <div className="segmented max-w-md">
          <Link href={basePath} className={group === "users" ? "active" : undefined}>
            Users
          </Link>
          <Link href={`${basePath}?group=actors`} className={group === "actors" ? "active" : undefined}>
            Actors
          </Link>
          <Link
            href={`${basePath}?group=directors`}
            className={group === "directors" ? "active" : undefined}
          >
            Directors
          </Link>
        </div>
      ) : null}

      {group === "users" ? (
        <ul className="space-y-2">
          {users.map((p) => (
            <li key={p.id}>
              <Link
                href={`/u/${p.username}`}
                className="flex items-center gap-3 rounded-[16px] border border-[var(--separator)] bg-[var(--bg-elevated)] px-4 py-3"
              >
                <div className="grid h-10 w-10 place-items-center overflow-hidden rounded-full bg-[var(--bg-secondary)] text-sm font-bold">
                  {p.avatar_path ? (
                    // eslint-disable-next-line @next/next/no-img-element
                    <img
                      src={avatarPublicUrl(p.avatar_path) ?? undefined}
                      alt=""
                      className="h-full w-full object-cover"
                    />
                  ) : (
                    (p.display_name || p.username).slice(0, 1).toUpperCase()
                  )}
                </div>
                <div>
                  <p className="font-semibold">{p.display_name || p.username}</p>
                  <p className="text-xs text-[var(--secondary)]">@{p.username}</p>
                </div>
              </Link>
            </li>
          ))}
          {users.length === 0 ? <li className="text-[var(--secondary)]">{emptyUsers}</li> : null}
        </ul>
      ) : (
        <ul className="space-y-2">
          {(group === "actors" ? actors : directors).map((p) => (
            <li key={p.personId}>
              <Link
                href={`/person/${p.personId}`}
                className="flex items-center gap-3 rounded-[16px] border border-[var(--separator)] bg-[var(--bg-elevated)] px-4 py-3"
              >
                <div className="grid h-10 w-10 place-items-center overflow-hidden rounded-full bg-[var(--bg-secondary)] text-sm font-bold">
                  {p.profilePath ? (
                    // eslint-disable-next-line @next/next/no-img-element
                    <img
                      src={profileUrl(p.profilePath) ?? undefined}
                      alt=""
                      className="h-full w-full object-cover"
                    />
                  ) : (
                    p.name.slice(0, 1).toUpperCase()
                  )}
                </div>
                <div>
                  <p className="font-semibold">{p.name}</p>
                  <p className="text-xs text-[var(--secondary)]">{p.department ?? "Person"}</p>
                </div>
              </Link>
            </li>
          ))}
          {(group === "actors" ? actors : directors).length === 0 ? (
            <li className="text-[var(--secondary)]">
              {group === "actors" ? "Not following any actors yet" : "Not following any directors yet"}
            </li>
          ) : null}
        </ul>
      )}
    </div>
  );
}
