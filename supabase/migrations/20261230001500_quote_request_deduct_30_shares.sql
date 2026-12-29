-- 명언 신청이 성공하면 신청용 공유 카운트를 0으로 리셋하지 않고 30회만 차감한다.
-- 30회를 넘겨 모은 공유는 다음 신청에 이어서 쓸 수 있다(예: 45회 → 신청 후 15회).
-- 조건 검사와 차감은 같은 행 잠금(for update) 안에서 이뤄지므로 음수가 되지 않는다.
create or replace function public.submit_quote_request(
  p_text_kr text,
  p_resoner_kr text,
  p_tag_kr text
)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_installation_id text := public.request_installation_id();
  v_quote_request_share_count integer;
  v_request_quote_id bigint;
begin
  if v_installation_id is null then
    raise exception 'invalid installation identity';
  end if;

  if length(trim(coalesce(p_text_kr, ''))) not between 1 and 1000
    or length(trim(coalesce(p_resoner_kr, ''))) not between 1 and 200
    or length(trim(coalesce(p_tag_kr, ''))) not between 1 and 100
  then
    raise exception 'invalid quote request';
  end if;

  select quote_request_share_count
    into v_quote_request_share_count
    from public.device_shares
   where device_id = v_installation_id
   for update;

  if coalesce(v_quote_request_share_count, 0) < 30 then
    raise exception '30 shares are required to submit a quote request';
  end if;

  insert into public.request_quotes (
    text_kr,
    resoner_kr,
    tag_kr,
    device_id
  )
  values (
    trim(p_text_kr),
    trim(p_resoner_kr),
    trim(p_tag_kr),
    v_installation_id
  )
  returning id into v_request_quote_id;

  update public.device_shares
     set quote_request_share_count = quote_request_share_count - 30,
         updated_at = now()
   where device_id = v_installation_id;

  return v_request_quote_id;
end;
$$;

revoke all on function public.submit_quote_request(text, text, text) from public;
grant execute on function public.submit_quote_request(text, text, text)
  to anon, authenticated;
