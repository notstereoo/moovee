-- Удаление собственного аккаунта: стирает пользователя в auth.users; профиль и все данные удаляются каскадом.
-- Выполнить в SQL Editor (режим Database) после 0001 и 0002.

create or replace function public.delete_my_account()
returns void language plpgsql security definer set search_path = '' as $$
begin
  if (select auth.uid()) is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;
  delete from auth.users where id = (select auth.uid());
end;
$$;

revoke execute on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
