import Link from "next/link";
import { CollectionCard } from "./CollectionCard";
import { FeedPostCard } from "./FeedPostCard";
import { FollowButton } from "./FollowButton";
import { PosterFan } from "./PosterFan";
import { ProfileEditor } from "./ProfileEditor";
import { peopleText, themeCssVars, themeForId } from "@/lib/themes";
import { backdropUrl } from "@/lib/media";
import type { Collection, FeedPost, Profile } from "@/lib/types";

export type ProfileSection = "collections" | "posts";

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
  section,
  sectionBasePath,
  collections,
  posts,
  favPosters,
  peopleCount,
  postersById = {},
  countsById = {},
  savesById = {},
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
  section: ProfileSection;
  sectionBasePath: string;
  collections: Collection[];
  posts: FeedPost[];
  favPosters: (string | null)[];
  peopleCount: number;
  postersById?: Record<string, (string | null)[]>;
  countsById?: Record<string, number>;
  savesById?: Record<string, number>;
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

  const postsEmpty = (
    <p className="profile-empty">
      {isMe
        ? "Nothing here yet — publish a collection or review to the feed."
        : "Nothing here yet"}
    </p>
  );

  const postsList =
    posts.length === 0 ? (
      postsEmpty
    ) : (
      <div className="profile-posts">
        {posts.map((post) => (
          <FeedPostCard key={post.id} post={post} viewerId={viewerId} />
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
                  style={{ background: `hsl(${avatarHue} 45% 58%)` }}
                  aria-hidden
                >
                  {initial}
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
                        <ProfileEditor
                          compact
                          initial={{
                            display_name: profile.display_name,
                            bio: profile.bio,
                            is_private: profile.is_private,
                            banner_backdrop: profile.banner_backdrop,
                          }}
                        />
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
                {isMe ? (
                  <>
                    <Link href="/profile/followers" className="profile-stat">
                      <strong>{followers}</strong> Followers
                    </Link>
                    <Link href="/profile/following" className="profile-stat">
                      <strong>{following}</strong> Following
                    </Link>
                  </>
                ) : (
                  <>
                    <span className="profile-stat">
                      <strong>{followers}</strong> Followers
                    </span>
                    <span className="profile-stat">
                      <strong>{following}</strong> Following
                    </span>
                  </>
                )}
                <span className="profile-stat">
                  <strong>{saves}</strong> Saves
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
                  href={isMe ? "/favorites" : `${sectionBasePath}?section=collections`}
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

                <div className="profile-tabs profile-mobile-only" role="tablist">
                  <Link
                    href={sectionBasePath}
                    className={section === "collections" ? "active" : undefined}
                    role="tab"
                    aria-selected={section === "collections"}
                  >
                    Collections
                  </Link>
                  <Link
                    href={`${sectionBasePath}?section=posts`}
                    className={section === "posts" ? "active" : undefined}
                    role="tab"
                    aria-selected={section === "posts"}
                  >
                    Posts
                  </Link>
                </div>

                <div className="profile-mobile-only">
                  {section === "collections" ? collectionsList : null}
                  {section === "posts" ? postsList : null}
                </div>

                <section className="profile-desktop-only profile-posts-panel">
                  <h2 className="profile-panel-title">Posts</h2>
                  {postsList}
                </section>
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
