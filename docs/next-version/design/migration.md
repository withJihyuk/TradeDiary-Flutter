# 이전 세부 설계

[구현 계획](../implementation-plan.md)의 0단계(강제 업데이트)와 데이터 이전, 전환 절차다.

## 1. 0단계: Flutter 앱의 강제 업데이트

### 설정 파일

CDN에 `app-config.json`을 둔다. 새 앱도 같은 파일을 읽는다.

```json
{
  "ios":     { "minBuild": 39, "latestBuild": 40, "storeUrl": "..." },
  "android": { "minBuild": 39, "latestBuild": 40, "storeUrl": "..." },
  "message": "새 감자일기로 업데이트해 주세요",
  "maintenance": null
}
```

- `minBuild`보다 낮으면 막는 화면, `latestBuild`보다만 낮으면 닫을 수 있는 안내를 띄운다.
- `maintenance`에 문구가 있으면 전환 중 안내를 띄우고 쓰기를 막는다. 전환하는 날 옛 앱에 쓴다.
- 캐시를 피하려고 요청에 짧은 쿼리 값을 붙이고, CDN 캐시 시간은 1분으로 둔다.
- 읽기에 실패하면 막지 않는다.

### Flutter 쪽 작업

- 시작할 때와 앱이 앞으로 올 때 설정을 읽는다. 빌드 번호는 `package_info_plus`로 얻는다.
- 막는 화면에서 업데이트 버튼을 누르기 전에 `DraftStore.sync()`를 한 번 돌리고 결과를 보여 준다: "기기에만 있던 글 N편을 저장했어요" 또는 "N편을 저장하지 못했어요. 업데이트해도 새 앱이 이 기기에서 이어서 가져와요".
- 1.0.22로 출시한다. 이 버전이 깔린 비율이 충분해질 때까지 기다린 뒤 전환한다.

## 2. 이전 스크립트

`apps/server/scripts/migrate-from-supabase.ts`. 옛 DB에 읽기 전용으로 접속해 새 DB에 쓴다.

### 순서

| 단계 | 원본 | 대상 | 규칙 |
| --- | --- | --- | --- |
| 1 | `auth.users` | `users` | ID 그대로. 이미 있으면 건너뜀 |
| 2 | `auth.identities` | `user_identities` | `provider`가 google·apple인 것만. `sub`는 `provider_id` |
| 3 | `public.profile` | `profiles` | 닉네임. 닉네임이 있으면 `onboarded_at`을 채운다 |
| 4 | (새로 만듦) | `books`, `book_members` | 사용자마다 나만의 일기장. `exp`는 `profile.exp` |
| 5 | `public.diary` (`isDraft = false`) | `diaries` | 아래 |
| 6 | `public.diary` (`isDraft = true`) | `drafts` | `revision`은 옛 값 그대로 |

일기 변환 규칙:

- `content`는 `migrateContent`로 Delta 배열로 바꾸고 `plain_text`를 채운다.
- `diary_date`는 옛 `diaryDate`, 없으면 옛 `createdAt`의 한국 날짜.
- `completed_at`은 옛 `completedAt`. 없으면 비워 둔다. 추측하지 않는다.
- `completion_id`는 비운다. 그래서 하루 한 편 인덱스에서 빠지고, 옛 중복 날짜가 그대로 보존된다.
- `date_reliable`은 `diary_date < 2026-03-01`이면 false.
- 고아 데이터(사용자 없는 일기·프로필)는 옮기지 않고 보고서에 수만 남긴다.

### 다시 돌릴 수 있게

- 모든 단계는 ID 기준 `insert ... on conflict do nothing`이다. 여러 번 돌려도 결과가 같다.
- 전환하는 날의 마지막 실행은 쓰기가 막힌 상태에서 돌리므로, 그 사이 바뀐 초안을 반영하려고 `drafts`와 `books.exp`는 `on conflict do update`로 덮는다. 새 서버에 사용자가 아직 쓰지 않은 시점이라 덮어도 잃는 것이 없다.

### 보고서

실행이 끝나면 다음을 비교해 출력하고, 하나라도 다르면 0이 아닌 종료 코드로 끝낸다.

- 사용자 수, 로그인 수단 수, 프로필 수
- 사용자별 완료 일기 수와 초안 수
- 사용자별 경험치
- 변환 뒤 평문이 비어 버린 일기 수 (원래 비어 있지 않았던 것)
- 사진 URL 수 (변환 전후 같아야 함)

## 3. 연습

전환 전 최소 두 번 한다.

1. 운영 DB를 덤프해 로컬 도커에 `potato_legacy`로 복원한다. 덤프 파일은 저장소 밖에 권한 0600으로 둔다.
2. 빈 새 DB에 마이그레이션을 적용하고 스크립트를 돌린다.
3. 보고서를 확인한다.
4. 새 앱 개발 빌드를 이 DB에 붙여 검증 계정으로 목록·검색·읽기·초안을 연다. 실제 사용자 계정으로 로그인하지 않는다.
5. 걸린 시간을 잰다. 전환하는 날 쓰기가 막히는 시간이 이 값에 달려 있다.

## 4. 전환하는 날

미리 할 것: 새 서버 운영 배포와 빈 DB 마이그레이션, 새 앱 심사 승인(iOS 수동 출시 대기, Android `draft`), 연습 두 번.

| 순서 | 할 일 | 확인 |
| --- | --- | --- |
| 1 | `app-config.json`에 `maintenance` 문구를 넣는다 | 옛 앱에 점검 안내가 뜸 |
| 2 | Supabase 쓰기를 막는다: `save_draft`·`finalize_diary`·`delete_draft` 실행 권한과 `diary`·`profile` 쓰기 권한 회수 | 검증 계정으로 쓰기가 실패함 |
| 3 | 이전 스크립트를 돌린다 | 보고서 일치 |
| 4 | iOS 수동 출시, Android 출시 | 스토어에 2.0.0이 보임 |
| 5 | `app-config.json`의 `minBuild`를 새 앱 빌드로 올리고 `maintenance`를 비운다 | 옛 앱이 업데이트 화면으로 막힘 |
| 6 | Sentry, 서버 오류율, 로그인 성공 수를 지켜본다 | 1시간 |

- 2~4 사이가 쓰기가 막히는 시간이다. 스토어 반영이 늦어지면 길어진다. 특히 Android는 출시를 눌러도 사용자에게 보이기까지 시간이 걸린다.
- 옛 Supabase와 이미지 Worker는 2주간 읽기 전용으로 둔다. 옛 사진 URL은 CDN이 계속 서비스한다.

## 5. 되돌리기

새 앱을 출시하기 전(4번 전)에 문제가 생기면: Supabase 쓰기 권한을 되살리고 `maintenance`를 비운다. 새 DB는 버리고 다음에 다시 이전한다.

새 앱 출시 뒤에는 되돌리지 않는다. 사용자가 새 서버에 쓴 내용을 옛 서버로 거꾸로 옮기는 장치가 없기 때문이다. 문제는 새 서버와 새 앱을 고쳐서 해결한다. 이 점 때문에 연습을 두 번 이상 한다.
