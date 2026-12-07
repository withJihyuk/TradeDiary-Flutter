# 서버 세부 설계

[구현 계획](../implementation-plan.md)의 서버 부분이다. 지금 Supabase의 동작을 그대로 옮기지 않고 Hono·Drizzle에 맞게 다시 짰다. 지켜야 하는 것은 사용자가 겪는 결과(하루 한 편, 충돌 시 내용 보존, 재시도해도 한 번만 반영, 한국 날짜)이고, 구현 방식은 바꿔도 된다.

## 1. 실행 환경

- Node.js 24 LTS, `@hono/node-server`. 컨테이너 이미지 하나로 k8s에 올린다.
- 설정은 시작할 때 Zod로 한 번 검증한다: `DATABASE_URL`, `JWT_PRIVATE_KEY`, `GOOGLE_CLIENT_IDS`, `APPLE_BUNDLE_ID`, `R2_*`, `CDN_URL`, `SENTRY_DSN`.
- 헬스체크: `GET /healthz`(프로세스), `GET /readyz`(DB 연결).
- 오류는 `@sentry/node`로 보낸다. 요청 로그에 본문과 토큰을 남기지 않는다.

```
apps/server/
  src/
    index.ts           서버 시작
    app.ts             라우트 조립, AppType 내보내기
    env.ts             설정 검증
    db/schema.ts       Drizzle 스키마
    db/client.ts
    auth/              토큰 검증, 세션, 미들웨어
    routes/            auth, me, books, diaries, drafts, uploads, events
    services/          일기 완료처럼 여러 테이블을 묶는 로직
    lib/               한국 날짜, 오류 형식, R2
  drizzle/             마이그레이션 SQL (drizzle-kit generate)
  scripts/migrate-from-supabase.ts
```

## 2. 데이터베이스

Drizzle 스키마 하나에서 마이그레이션과 타입을 만든다. 마이그레이션은 `drizzle-kit generate`로 SQL을 만들어 검토한 뒤 커밋하고, 배포 때 `migrate`로 적용한다. `push`는 로컬에서만 쓴다.

### 테이블

```ts
users            id uuid pk, created_at, deleted_at
user_identities  user_id → users, provider ('google'|'apple'), sub, email
                 unique(provider, sub)
sessions         id uuid pk, user_id → users, token_hash, previous_hash,
                 expires_at, created_at, last_used_at, user_agent
profiles         user_id pk → users, nickname varchar(30), onboarded_at
books            id uuid pk, kind ('personal'|'shared'), mode ('named'|'anonymous'),
                 name, owner_id → users, exp int,
                 turn_user_id, turn_started_at, created_at
book_members     book_id → books, user_id → users, role ('owner'|'member'),
                 position int, joined_at, left_at
                 pk(book_id, user_id)
diaries          id uuid pk, book_id → books, user_id → users,
                 title varchar(30), content jsonb, plain_text text, emotion,
                 diary_date date, completed_at, date_reliable bool,
                 completion_id uuid, created_at, updated_at
drafts           id uuid pk, book_id → books, user_id → users,
                 title, content jsonb, emotion,
                 revision bigint, last_mutation_id uuid,
                 created_at, updated_at
uploads          id uuid pk, user_id → users, object_key unique, sha256,
                 bytes, mime, created_at
                 unique(user_id, sha256)
events           id uuid pk(앱이 만든 값), user_id, name, props jsonb,
                 occurred_at, received_at
```

- 사용자를 지우면 연결된 행이 함께 지워지도록 외래 키를 `on delete cascade`로 둔다. `events`는 지우지 않고 `user_id`만 비운다.
- 완료된 일기와 초안을 테이블로 나눈다. 지금은 한 테이블에 `isDraft`로 섞여 있어서 모든 조회에 조건이 붙고, 완료 뒤 수정 규칙이 트리거로 복잡해졌다. 나누면 완료가 "초안을 지우고 일기를 넣는" 한 트랜잭션이 된다.
- 완료된 일기는 수정할 수 없다. 지금 앱도 완료 뒤 수정 기능이 없다. 그래서 `diaries`에는 `revision`이 없다.
- `emotion`은 `shared`의 감정 목록을 Zod enum과 DB check 제약으로 같이 둔다.

### 인덱스와 제약

```sql
-- 나만의 일기장에서 하루 한 편. 이전된 기존 중복은 completion_id가 비어 있어 제외된다.
create unique index diaries_personal_day on diaries (book_id, user_id, diary_date)
  where completion_id is not null;
create index diaries_book_date on diaries (book_id, diary_date desc, id desc);
create index drafts_owner on drafts (user_id, updated_at desc);
create index sessions_user on sessions (user_id);
```

- 하루 한 편은 나만의 일기장에만 적용해야 한다. 2단계에서 함께 쓰는 일기장은 차례 규칙이 대신한다. [로드맵](../roadmap.md) 3절에서 `diaries.book_kind`와 `diaries.deleted_at`을 1단계 스키마에 넣기로 확정했다. 위 인덱스의 조건에 `book_kind = 'personal'`을 더하고, 목록·요약·검색 쿼리는 `deleted_at is null`을 조건으로 갖는다.
- 검색은 처음엔 `strpos(lower(...))`로 순차 검색한다. 사용자별 일기가 수백 편 수준이라 충분하다. 느려지면 `pg_trgm` 인덱스를 추가한다.

## 3. 인증

### 로그인

| 경로 | 요청 | 검증 |
| --- | --- | --- |
| `POST /auth/google` | `{ idToken }` | Google JWKS 서명, `iss`, `aud`가 기존 웹·iOS 클라이언트 ID 중 하나, `exp` |
| `POST /auth/apple` | `{ idToken, nonce }` | Apple JWKS 서명, `iss`, `aud`가 iOS 번들 ID(`com.example.tradeDiary`), `sha256(nonce)`가 토큰의 `nonce`와 일치 |

- 검증은 `jose`의 `createRemoteJWKSet`과 `jwtVerify`로 한다. JWKS는 라이브러리가 캐시한다.
- `(provider, sub)`로 사용자를 찾고, 없으면 사용자·프로필·나만의 일기장·구성원 행을 한 트랜잭션으로 만든다.
- 응답: `{ accessToken, refreshToken, user: { id, nickname, onboarded } }`.
- Apple 로그인은 지금처럼 iOS에서만 보인다.

### 세션

- access token: EdDSA JWT, 15분, `sub`에 사용자 ID. 서버는 서명만 검증하고 DB를 보지 않는다.
- refresh token: 무작위 32바이트. DB에는 SHA-256만 저장. 기한 60일, 쓸 때마다 새 값으로 교체.
- `POST /auth/refresh`: 현재 해시와 맞으면 교체한다. 직전 해시(`previous_hash`)와 맞으면 앱이 응답을 못 받고 재시도한 경우로 보고, 30초 안이면 현재 토큰을 다시 발급한다. 그 밖의 재사용은 탈취로 보고 세션을 지운다.
- `POST /auth/logout`: 세션을 지운다.
- 인증 미들웨어는 `Authorization: Bearer`를 검증해 `c.var.userId`에 넣는다. 탈퇴한 사용자의 access token은 최대 15분 남지만, 사용자 행이 없으므로 쓰기는 외래 키에서 실패한다.

## 4. API

라우트는 Hono 체이닝으로 만들어 `AppType`을 내보내고, 앱은 `hc<AppType>`으로 호출한다. 입력은 `@hono/zod-validator`와 `shared`의 스키마로 검증한다.

### 오류 형식

모든 실패 응답은 `{ error: { code, message } }`다. `message`는 화면에 그대로 띄울 수 있는 한국어 문장이다. 전역 오류(401, 500)는 `ApplyGlobalResponse`로 클라이언트 타입에 합친다.

| 상태 | code |
| --- | --- |
| 400 | `invalid_request` |
| 401 | `unauthorized`, `session_expired` |
| 404 | `not_found` |
| 409 | `conflict`, `completed_elsewhere`, `duplicate_day` |
| 410 | `deleted_elsewhere` |
| 422 | `content_empty`, `content_too_long`, `too_many_images`, `image_not_uploaded` |

### 목록

| 경로 | 응답 |
| --- | --- |
| `GET /me` | `{ id, nickname, onboarded, personalBookId }` |
| `PATCH /me` | `{ nickname?, onboarded? }` → 갱신된 프로필 |
| `DELETE /me` | 204. 5절 |
| `GET /me/summary` | 홈과 위젯용. 아래 참고 |
| `GET /books` | `[{ id, kind, name, exp, level }]` |
| `GET /books/:bookId/diaries?q&cursor&limit` | `{ items, nextCursor }`. 완료된 일기, 최신순 |
| `GET /diaries/:id` | 일기 하나. 같은 일기장 구성원만 |
| `GET /drafts` | 내 초안 전체 (본문 포함, 보통 몇 개 수준) |
| `PUT /drafts/:id` | 초안 저장. 아래 |
| `DELETE /drafts/:id` | 초안 삭제. 아래 |
| `POST /drafts/:id/complete` | 완료. 아래 |
| `POST /uploads` | 사진 업로드 URL 발급. 6절 |
| `POST /events` | 측정 이벤트. 7절 |

- 목록은 `(diary_date, id)` 기준 커서 페이지다. 지금의 offset 방식은 새 글이 생기면 페이지가 밀린다.
- `GET /me/summary`는 지금 앱이 목록을 받아 계산하던 것을 서버가 한국 날짜 기준으로 계산해 준다: `{ level, exp, nextLevelExp, streak, streakEndDate, todayEmotion, weeklyEmotions, wroteToday }`. 홈, 완료 화면, 위젯이 같은 값을 쓴다.

### 초안 저장: `PUT /drafts/:id`

```
headers  Idempotency-Key: <mutationId>
body     { baseRevision, title, content, emotion }
```

| 상황 | 응답 |
| --- | --- |
| 초안이 없고 `baseRevision = 0` | 새로 만들고 200 `{ draft }` |
| 초안이 있고 `last_mutation_id`가 키와 같음 | 같은 요청의 재시도. 저장하지 않고 200 `{ draft }` |
| 초안이 있고 revision이 같음 | 저장, revision +1, 200 `{ draft }` |
| 초안이 있고 revision이 다름 | 409 `conflict`, `{ current: draft }` |
| 같은 ID의 일기가 완료됨 | 409 `completed_elsewhere`, `{ diary }` |
| 초안이 없고 `baseRevision > 0` | 410 `deleted_elsewhere` |

- 저장할 때는 내용 검사를 하지 않는다. 쓰는 중인 글은 비어 있거나 길 수 있다. 다만 로컬 경로 사진(`https://`로 시작하지 않는 이미지)은 422로 거절한다. 다른 기기에서 열 수 없기 때문이다.

### 초안 삭제: `DELETE /drafts/:id?baseRevision=n`

`Idempotency-Key` 헤더를 받는다. 지우면 204, 이미 없으면 204, revision이 다르면 409 `conflict`.

### 완료: `POST /drafts/:id/complete`

```
headers  Idempotency-Key: <completionId>
body     { baseRevision, title, content, emotion }
```

한 트랜잭션 안에서 다음을 한다.

1. 사용자 단위로 잠근다 (`pg_advisory_xact_lock`).
2. 같은 ID의 일기가 있으면: `completion_id`가 키와 같으면 재시도이므로 200 `{ diary }`, 다르면 409 `completed_elsewhere`.
3. 초안이 있으면 revision을 확인하고 다르면 409 `conflict`. 초안이 없으면 `baseRevision = 0`일 때만 진행한다(한 번도 서버에 안 올라간 글을 바로 완료하는 경우).
4. 내용을 검사한다: 평문 1~500자, 사진 10장 이하, 사진은 모두 `CDN_URL`로 시작. 글자 수는 JS 문자열 길이(UTF-16 단위)로 세므로 앱과 서버가 `shared`의 같은 함수를 쓴다.
5. 한국 날짜를 계산하고, 그날 일기가 있으면 409 `duplicate_day`.
6. `diaries`에 같은 ID로 넣고, 초안을 지우고, `books.exp`를 1 올린다.
7. 201 `{ diary, summary }`. 완료 화면이 레벨업 여부를 바로 그릴 수 있게 요약을 같이 준다.

## 5. 탈퇴: `DELETE /me`

1. 트랜잭션에서 사용자가 올린 사진의 `object_key` 목록을 읽고 사용자 행을 지운다. 연결된 행은 cascade로 지워진다.
2. 커밋 뒤 R2에서 사진을 지운다. 실패한 키는 Sentry에 남기고 응답은 성공으로 준다. 2단계에서 pg-boss를 넣으면 재시도 작업으로 바꾼다.
3. 이전된 옛 사진(소유자 기록 없음)은 지금처럼 지우지 않는다.

2단계부터는 함께 쓰는 일기장의 방장 넘기기가 여기에 붙는다.

## 6. 사진 업로드: `POST /uploads`

```
body     { sha256, bytes, mime }        mime: image/webp | image/jpeg | image/png, bytes ≤ 16MB
200      { url, upload: { url, headers } | null }
```

- 같은 사용자가 같은 해시를 이미 올렸으면 `upload: null`과 기존 CDN URL을 준다. 앱은 업로드를 건너뛴다.
- 처음이면 `uploads`에 기록하고, R2 PUT 서명 URL(10분)을 준다. `Content-Type`과 `Content-Length`를 서명에 넣어 다른 파일을 올릴 수 없게 한다.
- 객체 키는 `u/{userId}/{sha256}.{ext}`. 기존 Worker의 키와 겹치지 않는 접두사를 쓴다. (기존 Worker 저장소에서 키 형식 확인 필요)
- 서명은 `@aws-sdk/client-s3`와 `@aws-sdk/s3-request-presigner`로 R2의 S3 호환 주소에 한다.
- 업로드가 끝났는지 서버는 따로 확인하지 않는다. 앱이 업로드에 실패하면 그 사진이 든 글을 저장하지 못하고 재시도한다. 올라가지 않은 `uploads` 행은 나중에 정리 작업이 지운다.

## 7. 측정 이벤트: `POST /events`

```
body  { events: [{ id, name, props, occurredAt }] }   한 번에 최대 50개
```

- `name`은 `shared`의 목록(기획서 12절) 중 하나여야 한다. 모르는 이름은 버리고 나머지는 받는다.
- `id`가 같으면 무시한다. 앱이 재전송해도 한 번만 쌓인다.
- 로그인 전 이벤트(가이드 시작 등)를 위해 이 경로만 인증 없이도 받는다. 이때 `user_id`는 비고, 앱이 만든 설치 ID를 `props.installId`에 넣는다.

## 8. 테스트 (권장)

초안 저장·완료 규칙은 이 서버에서 가장 틀리기 쉬운 부분이다. 지금 `supabase/README.md`의 SQL 검증 항목을 Vitest 통합 테스트로 옮겨 로컬 도커 Postgres의 `potato_test` DB에 돌린다: 재시도 한 번만 반영, revision 충돌, 완료 재시도와 EXP 1회, 한국 자정 경계, 하루 한 편, 기존 중복 보존, 계정 격리, 로컬 경로 사진 거절, 500자 제한, 검색의 `%`·`_` 처리, 탈퇴 cascade.
