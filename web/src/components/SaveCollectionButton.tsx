"use client";

import { useRouter } from "next/navigation";
import { useState, useTransition } from "react";
import { createClient } from "@/lib/supabase/client";
import { saveCollection, unsaveCollection } from "@/lib/social";
import { toast } from "./Toast";

export function SaveCollectionButton({
  collectionId,
  viewerId,
  initiallySaved,
  size = 40,
}: {
  collectionId: string;
  viewerId: string;
  initiallySaved: boolean;
  size?: number;
}) {
  const router = useRouter();
  const [saved, setSaved] = useState(initiallySaved);
  const [pending, start] = useTransition();

  function toggle(e: React.MouseEvent) {
    e.preventDefault();
    e.stopPropagation();
    const next = !saved;
    setSaved(next);
    start(async () => {
      try {
        const supabase = createClient();
        if (next) await saveCollection(supabase, viewerId, collectionId);
        else await unsaveCollection(supabase, viewerId, collectionId);
        toast(next ? "Added to Saved collections" : "Removed from Saved collections");
        router.refresh();
      } catch {
        setSaved(!next);
        toast("Could not update");
      }
    });
  }

  return (
    <button
      type="button"
      disabled={pending}
      onClick={toggle}
      className={`glass-circle${saved ? " is-saved" : ""}`}
      style={{ width: size, height: size, fontSize: size > 36 ? 18 : 14 }}
      aria-label={saved ? "Unsave collection" : "Save collection"}
      title={saved ? "Saved" : "Save"}
    >
      {saved ? "✓" : "+"}
    </button>
  );
}
