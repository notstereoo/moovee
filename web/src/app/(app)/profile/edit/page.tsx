import { redirect } from "next/navigation";

/** Edit opens as a sheet from /profile; keep a route for deep links. */
export default function ProfileEditRedirect() {
  redirect("/profile?edit=1");
}
