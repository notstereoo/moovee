"use client";

import { useRouter } from "next/navigation";
import { useState, useTransition } from "react";
import { createClient } from "@/lib/supabase/client";
import { toggleFavoritePerson } from "@/lib/favorites";
import { toast } from "./Toast";

export function FavoritePersonButton({
  viewerId,
  person,
  asDirector,
  initiallyFavorite,
}: {
  viewerId: string;
  person: {
    id: number;
    name: string;
    profilePath?: string | null;
    knownForDepartment?: string | null;
  };
  asDirector: boolean;
  initiallyFavorite: boolean;
}) {
  const router = useRouter();
  const [fav, setFav] = useState(initiallyFavorite);
  const [pending, start] = useTransition();

  function toggle() {
    const next = !fav;
    setFav(next);
    start(async () => {
      try {
        const supabase = createClient();
        const result = await toggleFavoritePerson(supabase, viewerId, person, asDirector);
        setFav(result);
        toast(result ? "Added to Favorites" : "Removed");
        router.refresh();
      } catch {
        setFav(!next);
        toast("Could not update");
      }
    });
  }

  return (
    <button
      type="button"
      disabled={pending}
      onClick={toggle}
      className={`inline-flex items-center gap-2 rounded-full px-4 py-2 text-sm font-semibold ${
        fav ? "bg-[var(--pink)] text-white" : "border border-[var(--separator)] bg-[var(--bg-elevated)]"
      }`}
    >
      <span aria-hidden>{fav ? "♥" : "♡"}</span>
      {fav ? "Favorited" : "Favorite"}
    </button>
  );
}
