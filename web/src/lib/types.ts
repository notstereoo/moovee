export type MediaType = "movie" | "tv";

export type Profile = {
  id: string;
  username: string;
  display_name: string;
  bio: string;
  is_private: boolean;
  avatar_path: string | null;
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

export type FeedPost = {
  id: string;
  author_id: string;
  authorUsername: string;
  authorName: string;
  kind: "collection" | "review";
  caption: string;
  created_at: string;
  collection?: CollectionSnapshot | null;
  review?: ReviewSnapshot | null;
  likeCount: number;
  isLiked: boolean;
  commentCount: number;
};

export type PostComment = {
  id: string;
  post_id: string;
  author_id: string;
  authorUsername: string;
  authorName: string;
  text: string;
  created_at: string;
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
