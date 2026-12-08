import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";

export default async function RootPage() {
  const configured =
    process.env.NEXT_PUBLIC_SUPABASE_URL && process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY;

  if (!configured) {
    return (
      <main className="page-shell flex min-h-screen items-center justify-center py-16">
        <div className="glass-panel max-w-lg rounded-3xl p-8">
          <h1 className="font-[family-name:var(--font-display)] text-3xl">Novistar Web</h1>
          <p className="mt-3 text-[var(--muted)]">
            Скопируйте <code className="text-[var(--ink)]">web/.env.local.example</code> в{" "}
            <code className="text-[var(--ink)]">web/.env.local</code> и вставьте те же Supabase URL /
            ключ / TMDB proxy, что в iOS <code className="text-[var(--ink)]">Secrets.xcconfig</code>.
          </p>
        </div>
      </main>
    );
  }

  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();
  redirect(user ? "/home" : "/login");
}
