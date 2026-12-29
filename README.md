# 교환국

함께 일하는 팀 안에서 프로젝트 팀원을 찾는 워크스페이스의 웹 초안입니다.

- 제안자만 프로젝트와 포지션을 올립니다.
- 팀원은 빈자리의 지원 페이지에서 지원하거나, 제안자의 부탁에 답합니다.
- 프로젝트는 자세히, 포지션은 짧게 적습니다.

## 두 가지 모드

- **예시 모드:** `config.js`가 비어 있으면 예시 데이터로 열립니다. 바꾼 내용은 각자의 브라우저에만 저장됩니다.
- **실제 모드:** `config.js`에 Supabase 주소와 공개용 키를 넣으면 로그인과 공유 데이터를 씁니다.

`config.js`에는 공개용(publishable) 키만 넣습니다. 비밀 키(secret, service_role)는 저장소에 올리지 마세요.

## 구성

- `index.html`: 화면, 스타일, 동작
- `config.js`: Supabase 연결 정보
- `supabase/migrations`: 데이터베이스 구조와 권한 규칙
- `supabase/tests`: 권한 규칙 시험

빌드 과정이 없습니다. `main`에 올리면 GitHub Pages(https://papersky-korea.github.io/gyohwan/)에 자동으로 반영됩니다.

## 실제 모드 켜기

1. Supabase 프로젝트를 만들고 `supabase/migrations`의 SQL을 실행합니다.
2. Authentication의 URL 설정에 배포 주소를 넣습니다.
   지금은 메일 발송을 연결하지 않아 가입 메일 확인(Confirm email)을 꺼두었습니다. 제안자는 본인이 맞는지 확인한 뒤 승인합니다. 메일 발송을 연결하면 다시 켭니다.
3. `config.js`에 프로젝트 URL과 공개용 키를 넣습니다.
4. 제안자가 될 사람이 화면에서 가입한 뒤, SQL 편집기에서 한 번만 제안자로 지정합니다.

   ```sql
   update public.members set role = 'proposer', status = 'active'
   where id = (select id from auth.users where email = '제안자 이메일');
   ```

5. 이후 가입한 사람은 제안자가 팀원 화면에서 승인합니다.

## 권한

- 승인된 팀원만 프로젝트와 팀원 정보를 봅니다.
- 제안자만 프로젝트를 올리고, 고치고, 사람을 확정합니다.
- 팀원은 자기 이름으로만 지원하고 취소하며, 자기에게 온 부탁에만 답합니다.
