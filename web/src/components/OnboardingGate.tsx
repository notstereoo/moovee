"use client";

import { useEffect, useRef } from "react";
import { usePathname, useRouter } from "next/navigation";
import { DEMO_MODE } from "@/lib/demo";
import { getOnboardingStatus } from "@/lib/recommendations";
import { createClient } from "@/lib/supabase/client";

const SKIP_PREFIXES = ["/onboarding", "/login", "/signup", "/settings"];
const DONE_KEY = "novistar:onboarding-done";

/** Redirects to /onboarding when the cloud taste questionnaire has never been answered. */
export function OnboardingGate() {
  const pathname = usePathname();
  const router = useRouter();
  const checked = useRef(false);

  useEffect(() => {
    if (DEMO_MODE || checked.current) return;
    if (SKIP_PREFIXES.some((p) => pathname === p || pathname.startsWith(`${p}/`))) return;

    try {
      if (sessionStorage.getItem(DONE_KEY) === "1") {
        checked.current = true;
        return;
      }
    } catch {
      /* ignore */
    }

    checked.current = true;
    let cancelled = false;
    (async () => {
      try {
        const supabase = createClient();
        const {
          data: { session },
        } = await supabase.auth.getSession();
        if (!session?.user || cancelled) return;
        const status = await getOnboardingStatus(supabase, session.user.id);
        if (cancelled) return;
        if (status == null) {
          router.replace("/onboarding");
          return;
        }
        try {
          sessionStorage.setItem(DONE_KEY, "1");
        } catch {
          /* ignore */
        }
      } catch {
        /* Table missing or offline — don't block the app. */
      }
    })();

    return () => {
      cancelled = true;
    };
  }, [pathname, router]);

  return null;
}
