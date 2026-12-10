import { cache } from "react";
import type { User } from "@supabase/supabase-js";
import { createClient } from "@/lib/supabase/server";

/**
 * Сессия из cookie (без сети в Auth cloud).
 * getUser() на каждый RSC давал 0.5–1.5s к каждому экрану.
 */
export const getAuthUser = cache(async (): Promise<User | null> => {
  const { user } = await getAuthedClient();
  return user;
});

export const getAuthedClient = cache(async () => {
  const supabase = await createClient();
  const {
    data: { session },
  } = await supabase.auth.getSession();
  return { supabase, user: session?.user ?? null };
});
