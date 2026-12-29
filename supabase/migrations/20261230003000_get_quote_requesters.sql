-- 게시된 신청 명언(quotes.id = 'req_<신청 ID>')의 신청자 닉네임을 돌려준다.
-- 홈 카드에서 다른 사람이 신청한 명언에 신청자 닉네임을 표시하는 데 쓴다.
--
-- RLS 때문에 남의 request_quotes·users 행을 읽을 수 없어 함수로만 조회한다.
-- device_id는 설치 식별자이자 인증 수단이므로 결과에 절대 포함하지 않는다.
-- 승인 전 신청은 quotes에 없으므로 노출되지 않는다.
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
  left join public.users u on u.device_id = rq.device_id;
$$;

revoke all on function public.get_quote_requesters() from public;
grant execute on function public.get_quote_requesters() to anon, authenticated;

notify pgrst, 'reload schema';
