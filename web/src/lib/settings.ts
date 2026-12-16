import type { SupabaseClient } from "@supabase/supabase-js";

export async function signOut(supabase: SupabaseClient) {
  const { error } = await supabase.auth.signOut({ scope: "global" });
  if (error) throw error;
}

/** Повторный вход паролем, затем `delete_my_account`, затем выход. */
export async function deleteAccount(supabase: SupabaseClient, password: string) {
  const {
    data: { user },
    error: userError,
  } = await supabase.auth.getUser();
  if (userError || !user?.email) throw new Error("Not signed in");

  const { error: signError } = await supabase.auth.signInWithPassword({
    email: user.email,
    password,
  });
  if (signError) throw new Error("Incorrect password");

  const { error } = await supabase.rpc("delete_my_account");
  if (error) throw new Error(error.message || "Could not delete account");

  await supabase.auth.signOut({ scope: "global" }).catch(() => {});
}
