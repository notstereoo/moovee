"use client";

import Link from "next/link";
import { usePathname, useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";

const tabs = [
  { href: "/home", label: "Home" },
  { href: "/search", label: "Search" },
  { href: "/collections", label: "Collections" },
  { href: "/profile", label: "Profile" },
];

export function AppNav({ username, demo = false }: { username?: string | null; demo?: boolean }) {
  const pathname = usePathname();
  const router = useRouter();

  async function signOut() {
    if (demo) {
      router.replace("/home");
      return;
    }
    const supabase = createClient();
    await supabase.auth.signOut();
    router.replace("/login");
    router.refresh();
  }

  return (
    <header className="sticky top-0 z-40 border-b border-[var(--line)] bg-[color-mix(in_oklab,var(--bg)_72%,white)] backdrop-blur-xl">
      <div className="page-shell flex h-14 items-center justify-between gap-4 md:h-16">
        <Link href="/home" className="display text-[1.35rem] tracking-[-0.04em]">
          Novistar
        </Link>
        <nav className="hidden items-center gap-6 md:flex">
          {tabs.map((tab) => {
            const active = pathname === tab.href || pathname.startsWith(`${tab.href}/`);
            return (
              <Link
                key={tab.href}
                href={tab.href}
                className={`relative text-sm font-semibold transition ${
                  active ? "text-[var(--ink)]" : "text-[var(--muted)] hover:text-[var(--ink)]"
                }`}
              >
                {tab.label}
                {active ? (
                  <span className="absolute -bottom-1 left-0 h-[2px] w-full rounded-full bg-[var(--ember)]" />
                ) : null}
              </Link>
            );
          })}
        </nav>
        <div className="flex items-center gap-3 text-sm">
          {username ? <span className="hidden text-[var(--muted)] sm:inline">@{username}</span> : null}
          {demo ? (
            <span className="text-xs font-semibold uppercase tracking-[0.14em] text-[var(--ember)]">
              demo
            </span>
          ) : (
            <button
              type="button"
              onClick={signOut}
              className="text-sm font-medium text-[var(--muted)] hover:text-[var(--ink)]"
            >
              Log out
            </button>
          )}
        </div>
      </div>
      <nav className="page-shell flex gap-5 overflow-x-auto pb-3 md:hidden">
        {tabs.map((tab) => {
          const active = pathname === tab.href || pathname.startsWith(`${tab.href}/`);
          return (
            <Link
              key={tab.href}
              href={tab.href}
              className={`shrink-0 text-sm font-semibold ${
                active ? "text-[var(--ember)]" : "text-[var(--muted)]"
              }`}
            >
              {tab.label}
            </Link>
          );
        })}
      </nav>
    </header>
  );
}
