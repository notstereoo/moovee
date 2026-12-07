// Ссылка «Поделиться»: мессенджеры делают кликабельными только https-адреса,
// поэтому эта функция принимает .../functions/v1/open/movie/603 и перенаправляет в приложение (novistar://movie/603).
// Деплой (без проверки токена — ссылку открывает обычный браузер):
//   supabase functions deploy open --no-verify-jwt

Deno.serve((req) => {
  const match = new URL(req.url).pathname.match(/\/open\/(movie|tv)\/(\d{1,10})\/?$/);
  if (!match) return new Response("Not found", { status: 404 });
  return new Response(null, {
    status: 302,
    headers: { Location: `novistar://${match[1]}/${match[2]}` },
  });
});
