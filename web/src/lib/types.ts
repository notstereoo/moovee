export type MediaType = "movie" | "tv";

export type Profile = {
  id: string;
  username: string;
  display_name: string;
  bio: string;
  is_private: boolean;
  avatar_path: string | null;
  banner_media_type?: MediaType | null;
  banner_tmdb_id?: number | null;
  banner_backdrop: string;
  banner_poster: string;
  banner_title: string;
  favorites_theme_id?: string;
};

export type Movie = {
  id: number;
  title: string;
  overview: string | null;
  posterPath: string | null;
  backdropPath: string | null;
  releaseDate: string | null;
  voteAverage: number | null;
  runtime: number | null;
  genres: { id: number; name: string }[] | null;
  tagline?: string | null;
  certification?: string | null;
};

export type TitleVideo = {
  key: string;
  name: string;
  type: string;
  official: boolean;
  language: string | null;
  publishedAt: string | null;
};

export type WatchProvider = {
  id: number;
  name: string;
  logoPath: string | null;
};

export type WatchProviders = {
  link: string | null;
  stream: WatchProvider[];
  rent: WatchProvider[];
  buy: WatchProvider[];
};

export type TitleImage = {
  path: string;
  width: number;
  height: number;
};

export type SeasonSummary = {
  number: number;
  name: string;
  overview: string | null;
  episodeCount: number;
  airDate: string | null;
  posterPath: string | null;
  voteAverage: number | null;
};

export type Episode = {
  id: number;
  name: string;
  overview: string | null;
  airDate: string | null;
  episodeNumber: number;
  runtime: number | null;
  stillPath: string | null;
  voteAverage: number | null;
  voteCount: number | null;
};

export type SeasonDetail = {
  id: number;
  name: string;
  overview: string | null;
  seasonNumber: number;
  episodes: Episode[];
};

export type Franchise = {
  id: number;
  name: string;
  parts: Movie[];
};

export type TitleExtras = {
  trailer: TitleVideo | null;
  certification: string | null;
  tagline: string | null;
  providers: WatchProviders | null;
  backdrops: TitleImage[];
  posters: TitleImage[];
  similar: Movie[];
  recommendations: Movie[];
  seasons: SeasonSummary[];
  franchise: { id: number; name: string } | null;
};

export type MoviePage = {
  page: number;
  results: Movie[];
  totalPages: number;
};

export type Collection = {
  id: string;
  owner_id: string;
  title: string;
  details: string;
  is_public: boolean;
  cover_poster_path: string | null;
  theme_id: string;
  pin_position: number;
  is_watch_later: boolean;
  is_watched: boolean;
  created_at: string;
};

export type CollectionItem = {
  id: string;
  collection_id: string;
  media_type: MediaType;
  tmdb_id: number;
  position: number;
  added_at?: string;
  media?: {
    title: string;
    year: string | null;
    poster_path: string | null;
  } | null;
};

export type Rating = {
  user_id: string;
  media_type: MediaType;
  tmdb_id: number;
  rating: number;
};

export type Review = {
  id: string;
  author_id: string;
  media_type: MediaType;
  tmdb_id: number;
  body: string;
  has_spoilers: boolean;
  created_at: string;
  profiles?: Pick<Profile, "username" | "display_name" | "avatar_path"> | null;
};

export type CollectionSnapshot = {
  collectionID: string;
  title: string;
  details: string;
  themeID: string;
  posterPaths: string[];
  filmCount: number;
};

export type ReviewSnapshot = {
  reviewID: string;
  movieID: number;
  title: string;
  year?: string | null;
  posterPath?: string | null;
  rating: number;
  text: string;
};

export type Person = {
  id: number;
  name: string;
  biography: string | null;
  profilePath: string | null;
  knownForDepartment: string | null;
  birthday: string | null;
  placeOfBirth: string | null;
};

export type Credit = {
  id: number;
  name: string;
  character?: string | null;
  job?: string | null;
  profilePath: string | null;
  department?: string | null;
};
