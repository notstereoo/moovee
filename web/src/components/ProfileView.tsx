import Link from "next/link";
import { Settings } from "lucide-react";
import { CollectionCard } from "./CollectionCard";
import { FollowButton } from "./FollowButton";
import { PosterFan } from "./PosterFan";
import { ProfileEditor } from "./ProfileEditor";
import { peopleText, themeCssVars, themeForId } from "@/lib/themes";
import { appMediaId, avatarPublicUrl, backdropUrl, posterUrl } from "@/lib/media";
import type { Collection, Profile } from "@/lib/types";
import type { UserReviewRow } from "@/lib/reviews";

function seedHue(seed: string) {
  let n = 0;
  for (let i = 0; i < seed.length; i++) n = (n + seed.charCodeAt(i)) % 360;
  return n;
}

export function ProfileView({
  profile,
  isMe,
  viewerId,
  followers,
  following,
  saves,
  isFollowing = false,
  isFriend = false,
  canSeeContent = true,
  sectionBasePath,
  collections,
  favPosters,
  peopleCount,
  likes = 0,
  openEditor = false,
  postersById = {},
  countsById = {},
  savesById = {},
  reviews = [],
}: {
  profile: Profile;
  isMe: boolean;
  viewerId: string | null;
  followers: number;
  following: number;
  saves: number;
  isFollowing?: boolean;
  isFriend?: boolean;
  canSeeContent?: boolean;
  sectionBasePath: string;
  collections: Collection[];
  favPosters: (string | null)[];
  peopleCount: number;
  likes?: number;
  openEditor?: boolean;
  postersById?: Record<string, (string | null)[]>;
  countsById?: Record<string, number>;
  savesById?: Record<string, number>;
  reviews?: UserReviewRow[];
}) {
  const name = profile.display_name?.trim() || profile.username;
  const customBanner =
    backdropUrl(profile.banner_backdrop) ??
    backdropUrl(profile.banner_poster || null);
  const bannerSrc =
    customBanner ?? backdropUrl("/s3TBrRGB1iav7gFOCNx3H31MoES.jpg");
  const favTheme = themeForId(profile.favorites_theme_id || "", profile.username);
  const initial = (name || "?").slice(0, 1).toUpperCase();
  const avatarHue = seedHue(name);
  const avatarSrc = avatarPublicUrl(profile.avatar_path);

  const collectionsEmpty = (
    <p className="profile-empty">
      {isMe
        ? "Create your first collection on the Collections tab."
        : "This user hasn't shared anything yet."}
    </p>
  );

  const collectionsList =
    collections.length === 0 ? (
      collectionsEmpty
    ) : (
      <div className="cards-stack">
        {collections.map((c, i) => (
          <CollectionCard
            key={c.id}
            collection={c}
            mirrored={i % 2 === 1}
            posters={postersById[c.id] ?? [c.cover_poster_path]}
            count={countsById[c.id] ?? 0}
            saves={savesById[c.id] ?? 0}
          />
        ))}
      </div>
    );

  return (
    <div className="profile">
      <div className="profile-layout">
        <div className="profile-col-main">
          <div className="profile-banner">
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img src={bannerSrc!} alt="" className="profile-banner-img" />
            <div className="profile-banner-fade" />
          </div>

          <div className="profile-body">
            <div className="profile-intro">
              <div className="profile-header">
                <div
                  className="profile-avatar"
                  style={avatarSrc ? undefined : { background: `hsl(${avatarHue} 45% 58%)` }}
                  aria-hidden
                >
                  {avatarSrc ? (
                    // eslint-disable-next-line @next/next/no-img-element
                    <img src={avatarSrc} alt="" />
                  ) : (
                    initial
                  )}
                </div>

                <div className="profile-identity">
                  <div className="profile-identity-row">
                    <div className="profile-names">
                      <h1 className="profile-name">{name}</h1>
                      <p className="profile-handle">@{profile.username}</p>
                      {isFriend ? (
                        <span className="profile-badge">Friends</span>
                      ) : null}
                    </div>
                    <div className="profile-actions">
                      {isMe ? (
                        <>
                          <ProfileEditor
                            compact
                            startOpen={openEditor}
                            initial={{
                              display_name: profile.display_name,
                              bio: profile.bio,
                              is_private: profile.is_private,
                              banner_backdrop: profile.banner_backdrop,
                              banner_poster: profile.banner_poster,
                              banner_title: profile.banner_title,
                              banner_media_type: profile.banner_media_type ?? null,
                              banner_tmdb_id: profile.banner_tmdb_id ?? null,
                              avatar_path: profile.avatar_path,
                            }}
                          />
                          <Link href="/settings" className="profile-edit-btn" aria-label="Settings" title="Settings">
                            <Settings size={20} strokeWidth={1.75} aria-hidden />
                          </Link>
                        </>
                      ) : viewerId ? (
                        <FollowButton
                          viewerId={viewerId}
                          targetId={profile.id}
                          initiallyFollowing={isFollowing}
                          isFriend={isFriend}
                        />
                      ) : null}
                    </div>
                  </div>
                </div>
              </div>

              <div className="profile-stats">
                <Link
                  href={isMe ? "/profile/followers" : `${sectionBasePath}/followers`}
                  className="profile-stat"
                >
                  <strong>{followers}</strong> Followers
                </Link>
                <Link
                  href={isMe ? "/profile/following" : `${sectionBasePath}/following`}
                  className="profile-stat"
                >
                  <strong>{following}</strong> Following
                </Link>
                <span className="profile-stat">
                  <strong>{saves}</strong> Saves
                </span>
                <span className="profile-stat">
                  <strong>{likes}</strong> Likes
                </span>
              </div>

              {profile.bio ? (
                <p className="profile-bio">{profile.bio}</p>
              ) : isMe ? (
                <p className="profile-bio profile-bio-empty">Add a bio in Edit profile</p>
              ) : null}
            </div>

            {!canSeeContent ? (
              <div className="profile-private">
                <p className="profile-private-title">This profile is private</p>
                <p className="profile-private-text">
                  This user has hidden their collections, favorite movies and reviews.
                </p>
              </div>
            ) : (
              <div className="profile-main">
                <Link
                  href={isMe ? "/favorites" : `${sectionBasePath}/favorites`}
                  className="profile-favorites"
                  style={themeCssVars(favTheme) as React.CSSProperties}
                >
                  <span className="theme-blob" aria-hidden />
                  <div className="profile-favorites-inner">
                    <PosterFan paths={favPosters} title="Favorites" mainWidth={72} />
                    <div className="profile-favorites-copy">
                      <div className="profile-favorites-title">
                        <h2>Favorites</h2>
                        <span aria-hidden>❤</span>
                      </div>
                      <p>
                        {favPosters.length}{" "}
                        {favPosters.length === 1 ? "film" : "films"} · {peopleText(peopleCount)}
                      </p>
                    </div>
                  </div>
                </Link>

                <div className="profile-mobile-only">{collectionsList}</div>

                {reviews.length > 0 ? (
                  <section className="profile-reviews">
                    <h2 className="profile-panel-title">Reviews</h2>
                    <ul className="profile-reviews-list">
                      {reviews.map((r) => {
                        const titleId = appMediaId(r.media_type, r.tmdb_id);
                        const src = posterUrl(r.media?.poster_path, "w185");
                        return (
                          <li key={r.id}>
                            <Link href={`/title/${titleId}`} className="profile-review-row">
                              {src ? (
                                // eslint-disable-next-line @next/next/no-img-element
                                <img src={src} alt="" className="profile-review-poster" />
                              ) : (
                                <span className="profile-review-poster is-empty" />
                              )}
                              <div>
                                <p className="profile-review-title">
                                  {r.media?.title ?? "Title"}
                                  {r.media?.year ? ` (${r.media.year})` : ""}
                                </p>
                                <p className="profile-review-body">{r.body}</p>
                              </div>
                            </Link>
                          </li>
                        );
                      })}
                    </ul>
                  </section>
                ) : null}
              </div>
            )}
          </div>
        </div>

        {canSeeContent ? (
          <aside className="profile-col-side profile-desktop-only">
            <h2 className="profile-panel-title">Collections</h2>
            {collectionsList}
          </aside>
        ) : null}
      </div>
    </div>
  );
}
