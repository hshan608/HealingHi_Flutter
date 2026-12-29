-- 설치 ID는 x-installation-id 헤더로 보내는 인증 수단인데, 공개 이미지 경로에 그대로 들어가
-- 공유 랭킹의 프로필 사진과 게시된 신청 사진 URL로 누구나 알 수 있었다.
-- 경로에는 설치 ID의 단방향 해시인 공개 ID만 쓴다.
--
-- 공개 ID 계산식은 앱의 InstallationIdentity.publicIdOf()와 반드시 같아야 한다.
-- 다르면 모든 이미지 업로드가 RLS로 거부된다.
-- 설치 ID는 UUID v4(무작위 122비트)라 해시에서 원래 값을 역산할 수 없다.
create or replace function public.request_public_id()
returns text
language sql
stable
set search_path = ''
as $$
  select left(
    encode(
      sha256(
        convert_to(
          'healing-hi:public-id:v1:' || public.request_installation_id(),
          'UTF8'
        )
      ),
      'hex'
    ),
    32
  );
$$;

revoke all on function public.request_public_id() from public;
grant execute on function public.request_public_id() to anon, authenticated;

-- Storage: profiles/{공개 ID}.{ext}, quote_requests/{공개 ID}/{신청 ID}.{ext}
drop policy if exists avatars_select_own_uploads on storage.objects;
create policy avatars_select_own_uploads
on storage.objects for select
to anon, authenticated
using (
  bucket_id = 'avatars'
  and (
    (
      (storage.foldername(name))[1] = 'profiles'
      and split_part(storage.filename(name), '.', 1) = public.request_public_id()
    )
    or (
      (storage.foldername(name))[1] = 'quote_requests'
      and (storage.foldername(name))[2] = public.request_public_id()
    )
  )
);

drop policy if exists avatars_insert_own_uploads on storage.objects;
create policy avatars_insert_own_uploads
on storage.objects for insert
to anon, authenticated
with check (
  bucket_id = 'avatars'
  and lower(storage.extension(name)) in ('jpg', 'jpeg', 'png', 'webp', 'heic', 'heif')
  and (
    (
      (storage.foldername(name))[1] = 'profiles'
      and split_part(storage.filename(name), '.', 1) = public.request_public_id()
    )
    or (
      (storage.foldername(name))[1] = 'quote_requests'
      and (storage.foldername(name))[2] = public.request_public_id()
    )
  )
);

drop policy if exists avatars_update_own_uploads on storage.objects;
create policy avatars_update_own_uploads
on storage.objects for update
to anon, authenticated
using (
  bucket_id = 'avatars'
  and (
    (
      (storage.foldername(name))[1] = 'profiles'
      and split_part(storage.filename(name), '.', 1) = public.request_public_id()
    )
    or (
      (storage.foldername(name))[1] = 'quote_requests'
      and (storage.foldername(name))[2] = public.request_public_id()
    )
  )
)
with check (
  bucket_id = 'avatars'
  and (
    (
      (storage.foldername(name))[1] = 'profiles'
      and split_part(storage.filename(name), '.', 1) = public.request_public_id()
    )
    or (
      (storage.foldername(name))[1] = 'quote_requests'
      and (storage.foldername(name))[2] = public.request_public_id()
    )
  )
);

drop policy if exists avatars_delete_own_profile on storage.objects;
create policy avatars_delete_own_profile
on storage.objects for delete
to anon, authenticated
using (
  bucket_id = 'avatars'
  and (storage.foldername(name))[1] = 'profiles'
  and split_part(storage.filename(name), '.', 1) = public.request_public_id()
);

drop policy if exists request_quote_images_insert_own on public.request_quote_images;
create policy request_quote_images_insert_own
on public.request_quote_images for insert
to anon, authenticated
with check (
  exists (
    select 1
      from public.request_quotes
     where request_quotes.id = request_quote_images.request_quote_idx
       and request_quotes.device_id = public.request_installation_id()
  )
  and image_url like (
    '%/avatars/quote_requests/' || public.request_public_id() || '/%'
  )
);

-- profile_image_url은 랭킹으로 모두에게 공개되므로, 자기 공개 ID 경로만 저장할 수 있게 한다.
-- 구버전 앱이 설치 ID가 든 주소를 다시 저장하는 것도 여기서 막힌다.
drop policy if exists users_insert_own on public.users;
create policy users_insert_own
on public.users for insert
to anon, authenticated
with check (
  device_id = public.request_installation_id()
  and (
    profile_image_url is null
    or profile_image_url like (
      '%/avatars/profiles/' || public.request_public_id() || '.%'
    )
  )
);

drop policy if exists users_update_own on public.users;
create policy users_update_own
on public.users for update
to anon, authenticated
using (device_id = public.request_installation_id())
with check (
  device_id = public.request_installation_id()
  and (
    profile_image_url is null
    or profile_image_url like (
      '%/avatars/profiles/' || public.request_public_id() || '.%'
    )
  )
);

notify pgrst, 'reload schema';
