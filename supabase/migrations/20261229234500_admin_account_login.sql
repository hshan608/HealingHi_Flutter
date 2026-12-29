-- 관리자 인증을 공용 비밀번호에서 Supabase Auth 계정 방식으로 바꾼다.
--
-- 권한은 설치 ID가 아니라 로그인한 계정(auth.uid())으로 판정하므로, 기기를 바꾸거나
-- 앱을 재설치해도 같은 계정으로 로그인하면 관리할 수 있다. 계정이 있어도
-- private.admins에 등록되지 않으면 관리자 함수는 모두 42501로 거절된다.
--
-- 관리자 등록: insert into private.admins (user_id)
--              select id from auth.users where email = '<관리자 이메일>';
-- 관리자 해제: delete from private.admins
--              where user_id = (select id from auth.users where email = '<관리자 이메일>');

create table if not exists private.admins (
  user_id uuid primary key references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);

alter table private.admins enable row level security;
revoke all on table private.admins from public, anon, authenticated;

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
      from private.admins
     where user_id = (select auth.uid())
  );
$$;

-- 기존 비밀번호 방식 제거. 구버전 앱의 관리자 화면은 이 시점부터 동작하지 않는다.
drop function if exists public.admin_login(text);
drop function if exists public.admin_change_password(text, text);
drop function if exists public.admin_get_pending_quotes(text);
drop function if exists public.admin_approve_quote(text, bigint);
drop function if exists public.admin_reject_quote(text, bigint);
drop function if exists private.check_admin_password(text);
drop table if exists private.admin_login_attempts;
drop table if exists private.admin_config;

create or replace function public.admin_get_pending_quotes()
returns table (
  id bigint,
  text_kr text,
  text_eng text,
  resoner_kr text,
  resoner_eng text,
  tag_kr text,
  tag_eng text,
  imagefile text,
  device_id text,
  created_at timestamptz,
  is_accept integer,
  applicant_name text,
  image_url text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.is_admin() then
    raise exception 'admin privileges required' using errcode = '42501';
  end if;

  return query
  select
    rq.id,
    rq.text_kr,
    rq.text_eng,
    rq.resoner_kr,
    rq.resoner_eng,
    rq.tag_kr,
    rq.tag_eng,
    rq.imagefile,
    rq.device_id,
    rq.created_at,
    rq.is_accept,
    coalesce(u.user_id, '익명') as applicant_name,
    rqi.image_url
  from public.request_quotes rq
  left join public.users u on u.device_id = rq.device_id
  left join lateral (
    select image_row.image_url
      from public.request_quote_images image_row
     where image_row.request_quote_idx = rq.id
     order by image_row.id desc
     limit 1
  ) rqi on true
  where rq.is_accept is null
  order by rq.created_at asc;
end;
$$;

create or replace function public.admin_approve_quote(p_request_id bigint)
returns boolean
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_request public.request_quotes%rowtype;
begin
  if not public.is_admin() then
    raise exception 'admin privileges required' using errcode = '42501';
  end if;

  select *
    into v_request
    from public.request_quotes
   where id = p_request_id
     and is_accept is null
   for update;

  if not found then
    return false;
  end if;

  insert into public.quotes (
    id,
    text_kr,
    text_eng,
    resoner_kr,
    resoner_eng,
    tag_kr,
    tag_eng,
    imagefile
  )
  values (
    'req_' || v_request.id,
    v_request.text_kr,
    v_request.text_eng,
    v_request.resoner_kr,
    v_request.resoner_eng,
    v_request.tag_kr,
    v_request.tag_eng,
    v_request.imagefile
  )
  on conflict (id) do nothing;

  update public.request_quotes
     set is_accept = 1
   where id = v_request.id;

  return true;
end;
$$;

create or replace function public.admin_reject_quote(p_request_id bigint)
returns boolean
language plpgsql
volatile
security definer
set search_path = ''
as $$
begin
  if not public.is_admin() then
    raise exception 'admin privileges required' using errcode = '42501';
  end if;

  update public.request_quotes
     set is_accept = 0
   where id = p_request_id
     and is_accept is null;

  return found;
end;
$$;

-- public 스키마는 기본 권한으로 anon에도 EXECUTE를 부여하므로 anon까지 명시해 회수한다.
revoke all on function public.is_admin() from public, anon;
revoke all on function public.admin_get_pending_quotes() from public, anon;
revoke all on function public.admin_approve_quote(bigint) from public, anon;
revoke all on function public.admin_reject_quote(bigint) from public, anon;
grant execute on function public.is_admin() to authenticated;
grant execute on function public.admin_get_pending_quotes() to authenticated;
grant execute on function public.admin_approve_quote(bigint) to authenticated;
grant execute on function public.admin_reject_quote(bigint) to authenticated;

notify pgrst, 'reload schema';
