import { createServerClient } from "@supabase/ssr";
import { NextResponse, type NextRequest } from "next/server";
import { DEMO_MODE } from "@/lib/demo";
import { safeNextPath } from "@/lib/sessionLocal";

/**
 * Гейт навигации без сетевого getUser(): читаем JWT из cookie (getSession).
 * Раньше getUser() ходил в Auth cloud на каждый переход → 0.6–1.5s только в proxy.
 */
export async function updateSession(request: NextRequest) {
  let supabaseResponse = NextResponse.next({ request });
  const path = request.nextUrl.pathname;

  if (DEMO_MODE) {
    if (path === "/" || path === "/login" || path === "/signup") {
      const redirect = request.nextUrl.clone();
      redirect.pathname = "/home";
      redirect.search = "";
      return NextResponse.redirect(redirect);
    }
    return supabaseResponse;
  }

  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const key = process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY;
  if (!url || !key) return supabaseResponse;

  const supabase = createServerClient(url, key, {
    cookies: {
      getAll() {
        return request.cookies.getAll();
      },
      setAll(cookiesToSet) {
        cookiesToSet.forEach(({ name, value }) => request.cookies.set(name, value));
        supabaseResponse = NextResponse.next({ request });
        cookiesToSet.forEach(({ name, value, options }) =>
          supabaseResponse.cookies.set(name, value, options),
        );
      },
    },
  });

  const {
    data: { session },
  } = await supabase.auth.getSession();
  const user = session?.user ?? null;

  const isAuthPage = path === "/login" || path === "/signup";
  const isPublic =
    isAuthPage || path.startsWith("/auth") || path === "/" || path.startsWith("/_next") || path.startsWith("/room/");

  if (!user && !isPublic) {
    const redirect = request.nextUrl.clone();
    redirect.pathname = "/login";
    redirect.searchParams.set("next", `${path}${request.nextUrl.search}`);
    return NextResponse.redirect(redirect);
  }

  if (user && isAuthPage) {
    const next = safeNextPath(request.nextUrl.searchParams.get("next"));
    const redirect = request.nextUrl.clone();
    redirect.pathname = next.split("?")[0] || "/home";
    const qs = next.includes("?") ? next.slice(next.indexOf("?") + 1) : "";
    redirect.search = qs ? `?${qs}` : "";
    return NextResponse.redirect(redirect);
  }

  return supabaseResponse;
}
