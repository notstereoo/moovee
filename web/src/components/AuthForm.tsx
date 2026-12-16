"use client";

import { FormEvent, useState } from "react";
import { useRouter, useSearchParams } from "next/navigation";
import Link from "next/link";
import { createClient } from "@/lib/supabase/client";
import { isValidUsername } from "@/lib/media";
import { USERNAME_KEY, clearSessionLocalStorage, safeNextPath } from "@/lib/sessionLocal";

type Mode = "login" | "signup";

export function AuthForm({ mode }: { mode: Mode }) {
  const router = useRouter();
  const searchParams = useSearchParams();
  const [email, setEmail] = useState("");
  const [username, setUsername] = useState("");
  const [password, setPassword] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  async function onSubmit(e: FormEvent) {
    e.preventDefault();
    setError(null);
    setBusy(true);
    const supabase = createClient();

    try {
      // Drop previous account cache before adopting a new session.
      clearSessionLocalStorage();

      if (mode === "signup") {
        const name = username.trim().toLowerCase();
        if (!isValidUsername(name)) {
          throw new Error("Username: 3–20 chars, latin letters, digits, _");
        }
        if (password.length < 8) throw new Error("Password must be at least 8 characters");

        const { data: available, error: rpcError } = await supabase.rpc("username_available", {
          name,
        });
        if (rpcError) throw rpcError;
        if (!available) throw new Error("This username is taken");

        const { error: signError } = await supabase.auth.signUp({
          email: email.trim().toLowerCase(),
          password,
          options: { data: { username: name } },
        });
        if (signError) throw signError;
      } else {
        const { error: signError } = await supabase.auth.signInWithPassword({
          email: email.trim().toLowerCase(),
          password,
        });
        if (signError) throw signError;
      }

      try {
        const {
          data: { session },
        } = await supabase.auth.getSession();
        const meta = session?.user?.user_metadata?.username as string | undefined;
        if (meta) localStorage.setItem(USERNAME_KEY, meta);
        else if (mode === "signup") localStorage.setItem(USERNAME_KEY, username.trim().toLowerCase());
      } catch {
        /* ignore */
      }

      const next = safeNextPath(searchParams.get("next"));
      router.replace(next);
      router.refresh();
    } catch (err) {
      setError(err instanceof Error ? err.message : "Something went wrong");
    } finally {
      setBusy(false);
    }
  }

  const otherHref =
    mode === "login"
      ? `/signup${searchParams.get("next") ? `?next=${encodeURIComponent(searchParams.get("next")!)}` : ""}`
      : `/login${searchParams.get("next") ? `?next=${encodeURIComponent(searchParams.get("next")!)}` : ""}`;

  return (
    <main className="mx-auto flex min-h-screen w-full max-w-md flex-col justify-center px-6 py-12">
      <div className="mb-8 space-y-2 text-center">
        <div className="mx-auto mb-4 grid h-14 w-14 place-items-center rounded-[16px] bg-[var(--tint)]/15 text-2xl text-[var(--tint)]">
          ▣
        </div>
        <h1 className="large-title">Novistar</h1>
        <p className="text-[var(--secondary)]">Find movies and build collections</p>
      </div>

      <div className="segmented mb-5">
        <Link href={mode === "login" ? "/login" : otherHref} className={mode === "login" ? "active" : undefined}>
          Log in
        </Link>
        <Link href={mode === "signup" ? "/signup" : otherHref} className={mode === "signup" ? "active" : undefined}>
          Sign up
        </Link>
      </div>

      <form onSubmit={onSubmit} className="space-y-3">
        <input
          type="email"
          required
          autoComplete="email"
          placeholder="Email"
          value={email}
          onChange={(e) => setEmail(e.target.value)}
          className="w-full rounded-[10px] border border-[var(--separator)] bg-[var(--bg-elevated)] px-3 py-3 text-[15px] outline-none focus:border-[var(--tint)]"
        />
        {mode === "signup" ? (
          <input
            required
            autoComplete="username"
            placeholder="Username"
            value={username}
            onChange={(e) => setUsername(e.target.value)}
            className="w-full rounded-[10px] border border-[var(--separator)] bg-[var(--bg-elevated)] px-3 py-3 text-[15px] outline-none focus:border-[var(--tint)]"
          />
        ) : null}
        <input
          type="password"
          required
          autoComplete={mode === "login" ? "current-password" : "new-password"}
          placeholder={mode === "signup" ? "Password (8+ characters)" : "Password"}
          value={password}
          onChange={(e) => setPassword(e.target.value)}
          className="w-full rounded-[10px] border border-[var(--separator)] bg-[var(--bg-elevated)] px-3 py-3 text-[15px] outline-none focus:border-[var(--tint)]"
        />
        {error ? <p className="text-sm text-[#ff3b30]">{error}</p> : null}
        <button
          type="submit"
          disabled={busy}
          className="w-full rounded-[12px] bg-[var(--tint)] py-3.5 text-[17px] font-semibold text-white disabled:opacity-60"
        >
          {busy ? "…" : mode === "login" ? "Log in" : "Create account"}
        </button>
      </form>
      <p className="mt-4 text-center text-xs text-[var(--secondary)]">
        Same cloud account as the iOS app.
      </p>
    </main>
  );
}
