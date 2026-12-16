"use client";

import { useEffect } from "react";
import { usePathname, useRouter } from "next/navigation";
import { DEMO_MODE } from "@/lib/demo";
import { getOnboardingStatus } from "@/lib/recommendations";
import { createClient } from "@/lib/supabase/client";

const SKIP_PREFIXES = ["/onboarding", "/login", "/signup", "/settings"];

/** Redirects to /onboarding when the cloud taste questionnaire has never been answered. */
export function OnboardingGate() {
  const pathname = usePathname();
  const router = useRouter();

  useEffect(() => {
    if (DEMO_MODE) return;
    if (SKIP_PREFIXES.some((p) => pathname === p || pathname.startsWith(`${p}/`))) return;

    let cancelled = false;
    (async () => {
      try {
        const supabase = createClient();
        const {
          data: { session },
        } = await supabase.auth.getSession();
        if (!session?.user || cancelled) return;
        const status = await getOnboardingStatus(supabase, session.user.id);
        if (!cancelled && status == null) {
          router.replace("/onboarding");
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
