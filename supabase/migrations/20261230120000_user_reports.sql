-- 공유 랭킹에 보이는 다른 사용자의 닉네임·프로필 사진을 신고하고 숨기는 기능.
-- (Google Play 사용자 제작 콘텐츠 정책: 앱 안에서 신고·차단할 수 있어야 한다)
--
-- 앱에는 상대를 공개 ID(설치 ID의 단방향 해시)로만 알려 준다. 설치 ID는 인증 수단이므로
-- 신고자·대상 어느 쪽 것도 함수 결과에 넣지 않는다.
-- 두 테이블은 private 스키마에 두어 anon·authenticated가 직접 읽거나 쓸 수 없다.

-- public.request_public_id(), 앱의 InstallationIdentity.publicIdOf()와 계산식이 같아야 한다.
create or replace function private.public_id_of(p_device_id text)
returns text
language sql
stable
set search_path = ''
as $$
  select left(
    encode(
      sha256(convert_to('healing-hi:public-id:v1:' || p_device_id, 'UTF8')),
      'hex'
    ),
    32
  );
$$;

revoke all on function private.public_id_of(text) from public, anon, authenticated;

create table if not exists private.user_reports (
  id bigint generated always as identity primary key,
  reporter_device_id text not null,
  reported_device_id text not null
    references public.users (device_id) on update cascade on delete cascade,
  reason text not null
    check (reason in ('nickname', 'profile_image', 'impersonation', 'other')),
  -- 신고 뒤에 닉네임을 바꿔도 무엇이 신고됐는지 알 수 있도록 당시 값을 남긴다.
  reported_nickname text not null,
  created_at timestamptz not null default now(),
  resolved_at timestamptz
);

-- 처리 전에는 같은 사람이 같은 대상을 한 건만 신고할 수 있다.
create unique index if not exists user_reports_pending_unique
  on private.user_reports (reporter_device_id, reported_device_id)
  where resolved_at is null;
create index if not exists user_reports_reported_idx
  on private.user_reports (reported_device_id);

create table if not exists private.hidden_users (
  device_id text not null,
  hidden_device_id text not null
    references public.users (device_id) on update cascade on delete cascade,
  created_at timestamptz not null default now(),
  primary key (device_id, hidden_device_id)
);
create index if not exists hidden_users_hidden_idx
  on private.hidden_users (hidden_device_id);

alter table private.user_reports enable row level security;
alter table private.hidden_users enable row level security;
revoke all on table private.user_reports from public, anon, authenticated;
revoke all on table private.hidden_users from public, anon, authenticated;

-- 신고하면 대상은 신고자의 화면에서 바로 숨겨진다. 대상이 없으면 false.
create or replace function public.report_user(p_public_id text, p_reason text)
returns boolean
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_installation_id text := public.request_installation_id();
  v_target public.users%rowtype;
begin
  if v_installation_id is null then
    raise exception 'invalid installation identity';
  end if;
  if p_reason is null
    or p_reason not in ('nickname', 'profile_image', 'impersonation', 'other')
  then
    raise exception 'invalid report reason';
  end if;

  select * into v_target
    from public.users
   where private.public_id_of(device_id) = p_public_id;
  if not found then
    return false;
  end if;
  if v_target.device_id = v_installation_id then
    raise exception 'cannot report yourself';
  end if;

  -- 무차별 신고 방지
  if (
    select count(*)
      from private.user_reports
     where reporter_device_id = v_installation_id
       and created_at > now() - interval '1 day'
  ) >= 20 then
    raise exception 'daily report limit exceeded';
  end if;

  insert into private.user_reports (
    reporter_device_id, reported_device_id, reason, reported_nickname
  )
  values (v_installation_id, v_target.device_id, p_reason, v_target.user_id)
  on conflict (reporter_device_id, reported_device_id) where resolved_at is null
  do update set
    reason = excluded.reason,
    reported_nickname = excluded.reported_nickname,
    created_at = now();

  insert into private.hidden_users (device_id, hidden_device_id)
  values (v_installation_id, v_target.device_id)
  on conflict do nothing;

  return true;
end;
$$;

create or replace function public.set_user_hidden(p_public_id text, p_hidden boolean)
returns boolean
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_installation_id text := public.request_installation_id();
  v_target_device_id text;
begin
  if v_installation_id is null then
    raise exception 'invalid installation identity';
  end if;

  select device_id into v_target_device_id
    from public.users
   where private.public_id_of(device_id) = p_public_id;
  if not found or v_target_device_id = v_installation_id then
    return false;
  end if;

  if p_hidden then
    insert into private.hidden_users (device_id, hidden_device_id)
    values (v_installation_id, v_target_device_id)
    on conflict do nothing;
  else
    delete from private.hidden_users
     where device_id = v_installation_id
       and hidden_device_id = v_target_device_id;
  end if;
  return true;
end;
$$;

-- 랭킹: 신고·숨기기에 쓸 공개 ID와 숨김 여부를 추가한다. 숨긴 사용자는 순위가 밀리지
-- 않도록 자리를 남기고 닉네임과 사진만 가린다. 반환 형식이 바뀌어 다시 만든다.
drop function if exists public.get_share_leaderboard();

create function public.get_share_leaderboard()
returns table (
  rank bigint,
  display_name text,
  profile_image_url text,
  share_count integer,
  is_current_user boolean,
  public_id text,
  is_hidden boolean
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    rank() over (
      order by coalesce(ds.share_count, 0) desc, u.created_at asc, u.idx asc
    ) as rank,
    case when h.device_id is null then u.user_id else '숨긴 사용자' end
      as display_name,
    case when h.device_id is null then u.profile_image_url::text end
      as profile_image_url,
    coalesce(ds.share_count, 0)::integer as share_count,
    u.device_id = public.request_installation_id() as is_current_user,
    private.public_id_of(u.device_id) as public_id,
    h.device_id is not null as is_hidden
  from public.users u
  left join public.device_shares ds on ds.device_id = u.device_id
  left join private.hidden_users h
    on h.hidden_device_id = u.device_id
   and h.device_id = public.request_installation_id()
  order by coalesce(ds.share_count, 0) desc, u.created_at asc, u.idx asc
  limit 100;
$$;

-- 숨긴 사용자의 닉네임은 신청 명언 배지에도 표시하지 않는다.
create or replace function public.get_quote_requesters()
returns table (
  quote_id text,
  nickname text
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    q.id as quote_id,
    coalesce(nullif(trim(u.user_id), ''), '익명') as nickname
  from public.request_quotes rq
  join public.quotes q on q.id = 'req_' || rq.id
  left join public.users u on u.device_id = rq.device_id
  where not exists (
    select 1
      from private.hidden_users h
     where h.device_id = public.request_installation_id()
       and h.hidden_device_id = rq.device_id
  );
$$;

-- 관리자: 처리하지 않은 신고를 대상 사용자별로 묶어 돌려준다.
create or replace function public.admin_get_user_reports()
returns table (
  public_id text,
  nickname text,
  profile_image_url text,
  reported_nicknames text[],
  reasons text[],
  report_count bigint,
  last_reported_at timestamptz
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
    private.public_id_of(u.device_id),
    u.user_id,
    u.profile_image_url,
    array_agg(distinct r.reported_nickname),
    array_agg(distinct r.reason),
    count(*),
    max(r.created_at)
  from private.user_reports r
  join public.users u on u.device_id = r.reported_device_id
  where r.resolved_at is null
  group by u.idx
  order by count(*) desc, max(r.created_at) asc;
end;
$$;

-- 관리자: 닉네임을 '익명<번호>'로 되돌린다. 신고는 닫지 않는다.
create or replace function public.admin_reset_nickname(p_public_id text)
returns boolean
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_idx integer;
  v_nickname text;
begin
  if not public.is_admin() then
    raise exception 'admin privileges required' using errcode = '42501';
  end if;

  select idx into v_idx
    from public.users
   where private.public_id_of(device_id) = p_public_id;
  if not found then
    return false;
  end if;

  -- user_id는 UNIQUE라 누가 이미 같은 이름을 쓰면 임의 숫자를 덧붙인다.
  v_nickname := '익명' || v_idx;
  while exists (
    select 1 from public.users where user_id = v_nickname and idx <> v_idx
  ) loop
    v_nickname := '익명' || v_idx || floor(random() * 9000 + 1000)::integer;
  end loop;

  update public.users set user_id = v_nickname where idx = v_idx;
  return true;
end;
$$;

-- 관리자: 프로필 사진 연결을 끊는다. 파일은 SQL로 지울 수 없어 앱이 Storage API로 먼저 지운다.
create or replace function public.admin_remove_profile_image(p_public_id text)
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

  update public.users
     set profile_image_url = null
   where private.public_id_of(device_id) = p_public_id;
  return found;
end;
$$;

-- 관리자: 해당 사용자에 대한 미처리 신고를 모두 닫는다.
create or replace function public.admin_resolve_user_reports(p_public_id text)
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

  update private.user_reports r
     set resolved_at = now()
    from public.users u
   where u.device_id = r.reported_device_id
     and private.public_id_of(u.device_id) = p_public_id
     and r.resolved_at is null;
  return found;
end;
$$;

-- public 스키마의 새 함수는 기본 권한으로 anon에도 EXECUTE가 부여되므로 명시해 회수한다.
revoke all on function public.report_user(text, text) from public;
revoke all on function public.set_user_hidden(text, boolean) from public;
revoke all on function public.get_share_leaderboard() from public;
grant execute on function public.report_user(text, text) to anon, authenticated;
grant execute on function public.set_user_hidden(text, boolean) to anon, authenticated;
grant execute on function public.get_share_leaderboard() to anon, authenticated;

revoke all on function public.admin_get_user_reports() from public, anon;
revoke all on function public.admin_reset_nickname(text) from public, anon;
revoke all on function public.admin_remove_profile_image(text) from public, anon;
revoke all on function public.admin_resolve_user_reports(text) from public, anon;
grant execute on function public.admin_get_user_reports() to authenticated;
grant execute on function public.admin_reset_nickname(text) to authenticated;
grant execute on function public.admin_remove_profile_image(text) to authenticated;
grant execute on function public.admin_resolve_user_reports(text) to authenticated;

-- 관리자가 신고된 프로필 사진 파일을 Storage API로 지울 수 있게 한다.
-- 삭제 API는 대상 조회 권한도 요구한다.
drop policy if exists avatars_select_profiles_admin on storage.objects;
create policy avatars_select_profiles_admin
on storage.objects for select
to authenticated
using (
  bucket_id = 'avatars'
  and (storage.foldername(name))[1] = 'profiles'
  and public.is_admin()
);

drop policy if exists avatars_delete_profiles_admin on storage.objects;
create policy avatars_delete_profiles_admin
on storage.objects for delete
to authenticated
using (
  bucket_id = 'avatars'
  and (storage.foldername(name))[1] = 'profiles'
  and public.is_admin()
);

notify pgrst, 'reload schema';
