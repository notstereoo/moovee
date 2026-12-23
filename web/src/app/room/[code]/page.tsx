import { notFound } from "next/navigation";
import { RoomLanding } from "@/components/RoomLanding";

/** Ссылка-приглашение: открывается и без входа, чтобы можно было перейти в приложение. */
export default async function RoomInvitePage({ params }: { params: Promise<{ code: string }> }) {
  const { code } = await params;
  if (!/^[0-9]{6}$/.test(code)) notFound();
  return <RoomLanding code={code} />;
}
