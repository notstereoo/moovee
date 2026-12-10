import { redirect } from "next/navigation";
import { DEMO_MODE } from "@/lib/demo";
import { createClient } from "@/lib/supabase/server";

export default async function RootPage() {
  const configured =
    process.env.NEXT_PUBLIC_SUPABASE_URL && process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY;

  if (!configured) {
    return (
      <main className="shell flex min-h-screen items-center justify-center py-16">
        <div className="max-w-lg rounded-[24px] border border-[var(--separator)] bg-[var(--bg-elevated)] p-8">
          <h1 className="text-3xl font-bold tracking-tight">Novistar Web</h1>
          <p className="mt-3 text-[var(--secondary)]">
            Скопируйте <code className="text-[var(--label)]">web/.env.local.example</code> в{" "}
            <code className="text-[var(--label)]">web/.env.local</code> и вставьте те же Supabase URL /
            ключ / TMDB proxy, что в iOS <code className="text-[var(--label)]">Secrets.xcconfig</code>.
          </p>
        </div>
      </main>
    );
  }

  if (DEMO_MODE) redirect("/home");

  const supabase = await createClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();
  redirect(user ? "/home" : "/login");
}
