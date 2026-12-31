-- 홈 화면의 "이번 주 인기 명언"과 키워드 버블 크기에 쓰는 좋아요(보관) 집계를 돌려준다.
--
-- RLS 때문에 남의 users_quotes 행을 읽을 수 없어 함수로만 집계한다.
-- 누가 언제 눌렀는지 알 수 없도록 사용자·설치 ID·시각은 결과에 넣지 않는다.
--
-- popular_quote_id: 최근 7일 좋아요 수 → 누적 좋아요 수 → 가장 최근에 눌린 순으로 1위인 명언.
--                   최근 7일 기록이 없으면 누적 1위가 되고, 좋아요가 하나도 없으면 null이다.
-- tag_likes:        키워드(tag_kr)별 누적 좋아요 수. 좋아요가 없는 키워드는 빠진다.
create or replace function public.get_quote_popularity()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with likes as (
    select q.id as quote_id, trim(q.tag_kr) as tag_kr, uq.created_at
    from public.users_quotes uq
    join public.quotes q on q.id = uq.quotes_id
  ),
  popular as (
    select quote_id
    from likes
    group by quote_id
    order by
      count(*) filter (where created_at >= now() - interval '7 days') desc,
      count(*) desc,
      max(created_at) desc,
      quote_id
    limit 1
  ),
  tags as (
    select tag_kr, count(*) as like_count
    from likes
    where tag_kr <> ''
    group by tag_kr
  )
  select jsonb_build_object(
    'popular_quote_id', (select quote_id from popular),
    'tag_likes', coalesce(
      (select jsonb_object_agg(tag_kr, like_count) from tags),
      '{}'::jsonb
    )
  );
$$;

revoke all on function public.get_quote_popularity() from public;
grant execute on function public.get_quote_popularity() to anon, authenticated;

notify pgrst, 'reload schema';
