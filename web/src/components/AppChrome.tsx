"use client";

import Link from "next/link";
import { usePathname, useRouter } from "next/navigation";
import { FormEvent, useEffect, useState } from "react";
import { Clapperboard, Home, Sparkles, User } from "lucide-react";
import { DEMO_MODE, demoProfile } from "@/lib/demo";
import { USERNAME_KEY } from "@/lib/sessionLocal";
import { createClient } from "@/lib/supabase/client";
import { useLogoEmojiBurst } from "./LogoEmojiBurst";
import { RoomInviteBanner } from "./RoomInviteBanner";
import { ThemeToggle } from "./ThemeToggle";
import { SaveDialogHost } from "./SaveToCollection";
import { ToastHost } from "./Toast";

const tabs = [
  { href: "/home", label: "Home", match: ["/home"], Icon: Home },
  { href: "/discover", label: "Discover", match: ["/discover"], Icon: Sparkles },
  { href: "/collections", label: "Collections", match: ["/collections"], Icon: Clapperboard },
  { href: "/profile", label: "Profile", match: ["/profile", "/u", "/favorites", "/person"], Icon: User },
] as const;

const iconClass = "nav-ico";

function isActive(pathname: string, tab: (typeof tabs)[number]) {
  return tab.match.some((m) => pathname === m || pathname.startsWith(`${m}/`));
}

export function AppChrome({ demo = false }: { demo?: boolean }) {
  const pathname = usePathname();
  const router = useRouter();
  const [q, setQ] = useState("");
  const { fire: fireLogoBurst, layer: logoBurstLayer } = useLogoEmojiBurst();
  // Не читать localStorage в initial state — иначе hydration mismatch в Safari.
  const [username, setUsername] = useState<string | null>(demo || DEMO_MODE ? demoProfile.username : null);

  useEffect(() => {
    if (demo || DEMO_MODE) {
      setUsername(demoProfile.username);
      return;
    }
    try {
      const cached = localStorage.getItem(USERNAME_KEY);
      if (cached) setUsername(cached);
    } catch {
      /* ignore */
    }
    let cancelled = false;
    (async () => {
      try {
        const supabase = createClient();
        const {
          data: { session },
        } = await supabase.auth.getSession();
        if (!session?.user) {
          if (!cancelled) {
            setUsername(null);
            try {
              localStorage.removeItem(USERNAME_KEY);
            } catch {
              /* ignore */
            }
          }
          return;
        }
        const meta = session.user.user_metadata?.username as string | undefined;
        if (meta && !cancelled) {
          setUsername(meta);
          try {
            localStorage.setItem(USERNAME_KEY, meta);
          } catch {
            /* ignore */
          }
          return;
        }
        const { data } = await supabase
          .from("profiles")
          .select("username")
          .eq("id", session.user.id)
          .maybeSingle();
        if (!cancelled && data?.username) {
          setUsername(data.username);
          try {
            localStorage.setItem(USERNAME_KEY, data.username);
          } catch {
            /* ignore */
          }
        }
      } catch {
        /* ignore */
      }
    })();
    return () => {
      cancelled = true;
    };
  }, [demo]);

  function onSearch(e: FormEvent) {
    e.preventDefault();
    const query = q.trim();
    router.push(query ? `/search?q=${encodeURIComponent(query)}` : "/search");
  }

  return (
    <>
      <div className="desktop-tools">
        <form onSubmit={onSearch} className="desktop-search">
          <span className="search-ico" aria-hidden>
            <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2">
              <circle cx="11" cy="11" r="6.5" />
              <path d="M16.5 16.5 20 20" strokeLinecap="round" />
            </svg>
          </span>
          <input
            value={q}
            onChange={(e) => setQ(e.target.value)}
            placeholder="Search movies, people…"
            className="search-input"
            aria-label="Search"
          />
        </form>
        <div className="desktop-meta">
          {username ? <span className="desktop-user">@{username}</span> : null}
          {demo ? <span className="desktop-demo">demo</span> : null}
        </div>
      </div>

      <nav className="nav-pill" aria-label="Primary">
        <Link
          href="/home"
          className="nav-brand"
          aria-label="Novistar"
          onClick={(e) => {
            const el = e.currentTarget;
            fireLogoBurst(el.getBoundingClientRect());
          }}
        >
          <span className="nav-brand-mark" aria-hidden>
            N
          </span>
          <span className="nav-brand-name">Novistar</span>
        </Link>
        <div className="nav-links">
          {tabs.map((tab) => {
            const active = isActive(pathname, tab);
            const Icon = tab.Icon;
            return (
              <Link
                key={tab.href}
                href={tab.href}
                className={active ? "active" : undefined}
                aria-label={tab.label}
                title={tab.label}
                prefetch
              >
                <Icon className={iconClass} size={22} strokeWidth={1.75} aria-hidden />
                <span className="nav-label">{tab.label}</span>
              </Link>
            );
          })}
          <ThemeToggle className="nav-theme" />
        </div>
      </nav>
      <SaveDialogHost />
      <ToastHost />
      <RoomInviteBanner />
      {logoBurstLayer}
    </>
  );
}
