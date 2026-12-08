import { redirect } from "next/navigation";
import { AppChrome } from "@/components/AppChrome";
import { ensureSystemCollections } from "@/lib/collections";
import { DEMO_MODE, demoProfile } from "@/lib/demo";
import { createClient } from "@/lib/supabase/server";

export default async function AppLayout({ children }: { children: React.ReactNode }) {
  let username: string | null = demoProfile.username;

  if (!DEMO_MODE) {
    const supabase = await createClient();
    const {
      data: { user },
    } = await supabase.auth.getUser();
    if (!user) redirect("/login");
    await ensureSystemCollections(supabase, user.id);
    const { data: profile } = await supabase
      .from("profiles")
      .select("username")
      .eq("id", user.id)
      .maybeSingle();
    username = profile?.username ?? null;
  }

  return (
    <div className="app-frame min-h-screen">
      <AppChrome username={username} demo={DEMO_MODE} />
      {children}
    </div>
  );
}
