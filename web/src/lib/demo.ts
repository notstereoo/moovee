import type { Collection, CollectionItem, Movie, Profile, Review } from "./types";

export const DEMO_MODE =
  process.env.NEXT_PUBLIC_DEMO_MODE === "1" ||
  process.env.NEXT_PUBLIC_DEMO_MODE === "true" ||
  process.env.NEXT_PUBLIC_SUPABASE_URL?.includes("example.supabase.co");

export const demoProfile: Profile = {
  id: "00000000-0000-4000-8000-000000000001",
  username: "demo",
  display_name: "Demo Viewer",
  bio: "Temporary preview account — no cloud, just UI.",
  is_private: false,
  avatar_path: null,
  banner_backdrop: "/s3TBrRGB1iav7gFOCNx3H31MoES.jpg",
  banner_poster: "",
  banner_title: "Inception",
  favorites_theme_id: "ember",
};

/** Только пути с HTTP 200 на image.tmdb.org (проверено). */
export const demoMovies: Movie[] = [
  {
    id: 550,
    title: "Fight Club",
    overview:
      "An insomniac office worker and a devil-may-care soap maker form an underground fight club that evolves into something much more.",
    posterPath: "/pB8BM7pdSp6B6Ih7QZ4DrQ3PmJK.jpg",
    backdropPath: "/52AfXWuXCHn3UjD17rBruA9f5qb.jpg",
    releaseDate: "1999-10-15",
    voteAverage: 8.4,
    runtime: 139,
    genres: [
      { id: 18, name: "Drama" },
      { id: 53, name: "Thriller" },
    ],
  },
  {
    id: 278,
    title: "The Shawshank Redemption",
    overview:
      "Framed in the 1940s for the double murder of his wife and her lover, upstanding banker Andy Dufresne begins a new life at the Shawshank prison.",
    posterPath: "/9cqNxx0GxF0bflZmeSMuL5tnGzr.jpg",
    backdropPath: "/zfbjgQE1uSd9wiPTX4VzsLi0rGG.jpg",
    releaseDate: "1994-09-23",
    voteAverage: 8.7,
    runtime: 142,
    genres: [{ id: 18, name: "Drama" }],
  },
  {
    id: 238,
    title: "The Godfather",
    overview:
      "Spanning the years 1945 to 1955, a chronicle of the fictional Italian-American Corleone crime family.",
    posterPath: "/3bhkrj58Vtu7enYsRolD1fZdja1.jpg",
    backdropPath: "/tmU7GeKVybMWFButWEGl2M4GeiP.jpg",
    releaseDate: "1972-03-14",
    voteAverage: 8.7,
    runtime: 175,
    genres: [
      { id: 18, name: "Drama" },
      { id: 80, name: "Crime" },
    ],
  },
  {
    id: 424,
    title: "Schindler's List",
    overview:
      "The true story of how businessman Oskar Schindler saved over a thousand Jewish lives during the Holocaust.",
    posterPath: "/sF1U4EUQS8YHUYjNl3pMGNIQyr0.jpg",
    backdropPath: "/zb6fM1CX41D9rF9hdgclu0peUmy.jpg",
    releaseDate: "1993-12-15",
    voteAverage: 8.6,
    runtime: 195,
    genres: [
      { id: 18, name: "Drama" },
      { id: 36, name: "History" },
    ],
  },
  {
    id: 155,
    title: "The Dark Knight",
    overview:
      "Batman raises the stakes in his war on crime with the help of Lt. Jim Gordon and District Attorney Harvey Dent.",
    posterPath: "/qJ2tW6WMUDux911r6m7haRef0WH.jpg",
    backdropPath: "/s3TBrRGB1iav7gFOCNx3H31MoES.jpg",
    releaseDate: "2008-07-16",
    voteAverage: 8.5,
    runtime: 152,
    genres: [
      { id: 18, name: "Drama" },
      { id: 28, name: "Action" },
      { id: 80, name: "Crime" },
    ],
  },
  {
    id: 680,
    title: "Pulp Fiction",
    overview:
      "A burger-loving hit man, his philosophical partner, a drug-addled gangster's moll and a washed-up boxer converge in this sprawling crime caper.",
    posterPath: "/d5iIlFn5s0ImszYzBPb8JPIfbXD.jpg",
    backdropPath: "/suaEOtk1N1sgg2MTM7oZd2cfVp3.jpg",
    releaseDate: "1994-09-10",
    voteAverage: 8.5,
    runtime: 154,
    genres: [
      { id: 53, name: "Thriller" },
      { id: 80, name: "Crime" },
    ],
  },
  {
    id: 13,
    title: "Forrest Gump",
    overview:
      "A man with a low IQ has accomplished great things in his life and been present during significant historic events.",
    posterPath: "/arw2vcBveWOVZr6pxd9XTd1TdQa.jpg",
    backdropPath: "/zfbjgQE1uSd9wiPTX4VzsLi0rGG.jpg",
    releaseDate: "1994-06-23",
    voteAverage: 8.5,
    runtime: 142,
    genres: [
      { id: 35, name: "Comedy" },
      { id: 18, name: "Drama" },
    ],
  },
  {
    id: 496243,
    title: "Parasite",
    overview:
      "All unemployed, Ki-taek's family takes peculiar interest in the wealthy and glamorous Parks.",
    posterPath: "/7IiTTgloJzvGI1TAYymCfbfl3vT.jpg",
    backdropPath: "/tmU7GeKVybMWFButWEGl2M4GeiP.jpg",
    releaseDate: "2019-05-30",
    voteAverage: 8.5,
    runtime: 133,
    genres: [
      { id: 35, name: "Comedy" },
      { id: 53, name: "Thriller" },
      { id: 18, name: "Drama" },
    ],
  },
  {
    id: 27205,
    title: "Inception",
    overview:
      "Cobb, a skilled thief who commits corporate espionage by infiltrating the subconscious of his targets, is offered a chance to regain his old life.",
    posterPath: "/oYuLEt3zVCKq57qu2F8dT7NIa6f.jpg",
    backdropPath: "/s3TBrRGB1iav7gFOCNx3H31MoES.jpg",
    releaseDate: "2010-07-15",
    voteAverage: 8.4,
    runtime: 148,
    genres: [
      { id: 28, name: "Action" },
      { id: 878, name: "Science Fiction" },
      { id: 12, name: "Adventure" },
    ],
  },
  {
    id: 157336,
    title: "Interstellar",
    overview:
      "The adventures of a group of explorers who make use of a newly discovered wormhole to surpass the limitations on human space travel.",
    posterPath: "/gEU2QniE6E77NI6lCU6MxlNBvIx.jpg",
    backdropPath: "/2u7zbn8EudG6kLlBzUYqP8RyFU4.jpg",
    releaseDate: "2014-11-05",
    voteAverage: 8.5,
    runtime: 169,
    genres: [
      { id: 12, name: "Adventure" },
      { id: 18, name: "Drama" },
      { id: 878, name: "Science Fiction" },
    ],
  },
  {
    id: 122,
    title: "The Lord of the Rings: The Return of the King",
    overview:
      "Aragorn is revealed as the heir to the ancient kings as he, Gandalf and the other members of the broken fellowship continue the fight for Gondor.",
    posterPath: "/rCzpDGLbOoPwLjy3OAm5NUPOTrC.jpg",
    backdropPath: "/2u7zbn8EudG6kLlBzUYqP8RyFU4.jpg",
    releaseDate: "2003-12-17",
    voteAverage: 8.5,
    runtime: 201,
    genres: [
      { id: 12, name: "Adventure" },
      { id: 14, name: "Fantasy" },
    ],
  },
  {
    id: -1396,
    title: "Breaking Bad",
    overview:
      "A chemistry teacher diagnosed with inoperable lung cancer turns to manufacturing and selling methamphetamine.",
    posterPath: "/ggFHVNu6YYI5L9pCfOacjizRGt.jpg",
    backdropPath: "/tsRy63Mu5cu8etL1X7ZLyf7UP1M.jpg",
    releaseDate: "2008-01-20",
    voteAverage: 8.9,
    runtime: 49,
    genres: [
      { id: 18, name: "Drama" },
      { id: 80, name: "Crime" },
    ],
  },
  {
    id: -66732,
    title: "Stranger Things",
    overview:
      "When a young boy vanishes, a small town uncovers a mystery involving secret experiments, terrifying supernatural forces and one strange little girl.",
    posterPath: "/49WJfeN0moxb9IPfGn8AIqMGskD.jpg",
    backdropPath: "/56v2KjBlU4XaOv9rVYEQypROD7P.jpg",
    releaseDate: "2016-07-15",
    voteAverage: 8.6,
    runtime: 50,
    genres: [
      { id: 18, name: "Drama" },
      { id: 9648, name: "Mystery" },
    ],
  },
];

const watchLaterId = "11111111-1111-4111-8111-111111111111";
const watchedId = "22222222-2222-4222-8222-222222222222";
const mindId = "33333333-3333-4333-8333-333333333333";
const nightsId = "44444444-4444-4444-8444-444444444444";

export const demoCollections: Collection[] = [
  {
    id: watchLaterId,
    owner_id: demoProfile.id,
    title: "Watch later",
    details: "",
    is_public: false,
    cover_poster_path: demoMovies[8].posterPath,
    theme_id: "fog",
    pin_position: -1,
    is_watch_later: true,
    is_watched: false,
    created_at: new Date().toISOString(),
  },
  {
    id: watchedId,
    owner_id: demoProfile.id,
    title: "Watched",
    details: "",
    is_public: false,
    cover_poster_path: demoMovies[1].posterPath,
    theme_id: "slate",
    pin_position: -1,
    is_watch_later: false,
    is_watched: true,
    created_at: new Date().toISOString(),
  },
  {
    id: mindId,
    owner_id: demoProfile.id,
    title: "Mind-benders",
    details: "Films that mess with time, identity, and reality.",
    is_public: true,
    cover_poster_path: demoMovies[8].posterPath,
    theme_id: "ember",
    pin_position: 0,
    is_watch_later: false,
    is_watched: false,
    created_at: new Date().toISOString(),
  },
  {
    id: nightsId,
    owner_id: demoProfile.id,
    title: "Friday nights",
    details: "Crime, tension, and perfect rewatch energy.",
    is_public: true,
    cover_poster_path: demoMovies[0].posterPath,
    theme_id: "midnight",
    pin_position: 1,
    is_watch_later: false,
    is_watched: false,
    created_at: new Date().toISOString(),
  },
];

function itemsFor(collectionId: string, movies: Movie[]): CollectionItem[] {
  return movies.map((m, i) => ({
    id: `${collectionId}-${m.id}`,
    collection_id: collectionId,
    media_type: m.id < 0 ? "tv" : "movie",
    tmdb_id: Math.abs(m.id),
    position: i,
    media: {
      title: m.title,
      year: m.releaseDate?.slice(0, 4) ?? null,
      poster_path: m.posterPath,
    },
  }));
}

export const demoItems: Record<string, CollectionItem[]> = {
  [watchLaterId]: itemsFor(watchLaterId, [demoMovies[0], demoMovies[7]]),
  [watchedId]: itemsFor(watchedId, [demoMovies[1], demoMovies[2], demoMovies[4]]),
  [mindId]: itemsFor(mindId, [demoMovies[8], demoMovies[9], demoMovies[5]]),
  [nightsId]: itemsFor(nightsId, [demoMovies[0], demoMovies[5], demoMovies[4], demoMovies[11]]),
};

export const demoReviews: Review[] = [
  {
    id: "r1",
    author_id: demoProfile.id,
    media_type: "movie",
    tmdb_id: 27205,
    body: "A gorgeous puzzle-box thriller. The hallway fight still hits every time.",
    has_spoilers: false,
    created_at: new Date().toISOString(),
    profiles: {
      username: demoProfile.username,
      display_name: demoProfile.display_name,
      avatar_path: null,
    },
  },
  {
    id: "r2",
    author_id: "guest",
    media_type: "movie",
    tmdb_id: 27205,
    body: "Hans Zimmer energy even when Zimmer isn't credited in your headcanon.",
    has_spoilers: false,
    created_at: new Date().toISOString(),
    profiles: {
      username: "cinephile",
      display_name: "Cinephile",
      avatar_path: null,
    },
  },
  {
    id: "r3",
    author_id: demoProfile.id,
    media_type: "movie",
    tmdb_id: 550,
    body: "Still the cleanest twist landing in mainstream cinema.",
    has_spoilers: true,
    created_at: new Date().toISOString(),
    profiles: {
      username: demoProfile.username,
      display_name: demoProfile.display_name,
      avatar_path: null,
    },
  },
];

export function demoMovieById(id: number): Movie | undefined {
  return demoMovies.find((m) => m.id === id);
}

export function demoSearch(query: string, series = false): Movie[] {
  const q = query.trim().toLowerCase();
  return demoMovies.filter((m) => {
    const isSeries = m.id < 0;
    if (series !== isSeries) return false;
    return !q || m.title.toLowerCase().includes(q);
  });
}

export function demoPage(movies: Movie[], page = 1) {
  return { page, results: movies, totalPages: 1 };
}
