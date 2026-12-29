-- request_quote_images의 조회·등록 정책은 하위 쿼리에서 request_quotes.device_id를 참조한다.
-- 정책의 하위 쿼리는 호출 역할(anon)의 권한으로 실행되는데, 202607280002에서 id 컬럼만
-- 허용해 이미지 조회·등록이 모두 42501(permission denied for table request_quotes)로 실패했다.
-- 신청 명언이 하나라도 게시되면 홈·검색 목록 전체가 로드되지 않는다.
--
-- 행 범위는 request_quotes_select_own 정책이 자기 신청으로 제한하므로,
-- 이 권한으로 다른 설치의 device_id가 노출되지는 않는다.
grant select (device_id) on public.request_quotes to anon, authenticated;
