# 앱 세부 설계

[구현 계획](../implementation-plan.md)의 앱 부분이다. Expo SDK 58, React Native 0.88, TypeScript. 지금 Flutter 앱의 화면과 동작을 옮기되 구조는 Expo 방식에 맞춘다.

## 1. 구조

```
apps/mobile/
  app.config.ts
  eas.json
  src/
    app/                      Expo Router 화면
      _layout.tsx             공급자, 폰트, Sentry, 로그인 상태에 따른 보호 라우트
      login.tsx
      (onboarding)/start.tsx, nickname.tsx
      (tabs)/_layout.tsx, home.tsx, diary.tsx, my.tsx
      write.tsx               ?draftId
      select.tsx              ?draftId  감정 선택과 완료
      read/[id].tsx
      drafts.tsx
      settings.tsx
      delete-account.tsx
    features/
      auth/                   로그인, 토큰 보관, 갱신
      drafts/                 로컬 저장소, 동기화 엔진, 옛 초안 가져오기
      editor/                 시험판의 QuillEditor·Toolbar·DeltaView
      home/                   감자, 말풍선, 성장 막대
      notifications/
      widget/
      events/
    lib/                      api 클라이언트, 로컬 DB, 파일 경로, 디자인 토큰
  modules/potato-native/      로컬 Expo 모듈 (위젯 갱신, 옛 설정 읽기)
  targets/widget/             iOS 위젯 확장 (Swift)
  plugins/                    Android 위젯 등록 config plugin
```

- 경로는 지금 앱과 같게 둔다. 알림과 위젯은 `potatoDiary://write`로, 읽기는 `/read/:id`로 들어온다. `app.config.ts`의 `scheme`에 `potatoDiary`와 `tradediary`를 모두 둔다.
- 로그인 여부와 첫 실행 완료 여부로 화면 묶음을 나눈다. Expo Router의 보호 라우트(`Stack.Protected`)를 쓴다. SDK 58 문서로 사용법을 확인하고 쓴다.

## 2. 서버 통신

- `hc<AppType>`으로 만든 클라이언트 하나를 쓴다. `fetch`를 감싸 `Authorization`을 넣고, 401 `session_expired`면 refresh를 한 번만(동시에 여러 요청이 와도 하나로 묶어) 돌린 뒤 재요청한다. refresh가 실패하면 로그아웃 처리한다.
- refresh token은 `expo-secure-store`, access token은 메모리에만 둔다.
- 서버 상태는 TanStack Query로 관리한다.

| 키 | 경로 | 갱신 시점 |
| --- | --- | --- |
| `['me']` | `GET /me` | 닉네임 변경, 로그인 |
| `['summary']` | `GET /me/summary` | 완료, 앱 복귀, 한국 날짜가 바뀔 때 |
| `['diaries', bookId, q]` | `GET /books/:id/diaries` (무한 스크롤) | 완료 |
| `['diary', id]` | `GET /diaries/:id` | 없음 (완료 뒤 수정 불가) |

- 완료 응답에 일기와 요약이 같이 오므로, 완료 직후에는 다시 요청하지 않고 캐시에 바로 넣는다.
- 사용자가 바뀌면(로그아웃, 다른 계정 로그인) 캐시를 비운다. 지금 앱에서 계정 전환 직전 요청이 섞이던 문제를 이 한 곳에서 막는다.

## 3. 초안

### 로컬 저장소

지금은 JSON 파일 하나를 통째로 다시 쓰고, 손상되면 `.corrupt`로 옮기는 처리를 직접 한다. 새 앱은 `expo-sqlite`와 Drizzle을 쓴다. 트랜잭션과 손상 방지를 SQLite가 맡고, 서버와 같은 ORM이라 스키마 작성 방식도 같다.

```ts
drafts        id, user_id, book_id, title, content(json text), emotion,
              base_revision, mutation_id, completion_id,
              dirty, deleted, conflict, updated_at
draft_images  draft_id, local_uri, remote_url, sha256
event_outbox  id, name, props, occurred_at
kv            key, value     알림 시간, 설치 ID, 가져오기 완료 표시 등
```

- 사진 파일은 `Paths.document/drafts-v2/{userId}/{uuid}.webp`에 둔다. Android에서 옛 Flutter 앱의 `drafts/` 폴더와 겹치지 않게 하려는 이름이다.
- 사용자별로 `user_id`를 조건에 넣고, 로그인한 사용자와 다른 행은 읽지 않는다.
- 로그아웃하면 보존하고, 탈퇴하면 그 사용자의 행과 사진 폴더를 지운다.
- 시작할 때 어느 초안에서도 참조하지 않는 사진 파일을 지운다.

### 편집과 저장

- 편집기에서 바뀔 때마다 300ms 뒤 로컬 DB에 쓴다. 이때 `mutation_id`를 새로 만들고 `dirty`를 켠다.
- 빈 글(제목·본문·사진 모두 없음)은 처음부터 저장하지 않는다.
- 화면 상태 문구는 지금과 같다: 저장 중, 이 기기에 보관됨, 동기화 중, 자동 저장됨, 이 기기에 보관 중 · 연결을 확인해 주세요.

### 동기화 엔진

`features/drafts/sync.ts`. 지금 `DraftStore`의 규칙을 옮기되 화면 코드와 분리한다.

- 마지막 편집 2초 뒤, 앱이 앞으로 올 때, 네트워크가 돌아올 때 실행한다. 한 번에 하나만 돈다.
- `dirty`인 초안마다:
  1. 로컬 경로 사진을 올린다(4절). 올린 결과는 `draft_images`에 바로 기록해서 다음에 다시 올리지 않는다.
  2. 본문의 로컬 경로를 CDN URL로 바꾼 내용으로 `PUT /drafts/:id`(삭제면 `DELETE`)를 보낸다.
  3. 결과에 따라:

| 응답 | 처리 |
| --- | --- |
| 200 | `base_revision` 갱신. 보내는 동안 다시 편집되지 않았으면(`mutation_id` 그대로) `dirty`를 끈다 |
| 204 (삭제) | 로컬 행 삭제 |
| 409 `conflict`, 409 `completed_elsewhere`, 410 | 로컬 내용을 새 ID의 초안으로 복사하고 `conflict` 표시(갈래 만들기). 서버 쪽 초안이 있으면 그것을 원래 ID로 받는다 |
| 422 `image_not_uploaded` | 사진이 깨진 경우. 재시도하지 않고 "사진을 다시 넣어 주세요"를 표시 |
| 네트워크 오류, 5xx | 2·5·15·30초 간격으로 4번 재시도. 그 뒤엔 다음 실행 계기를 기다린다 |

- 초안 목록 화면을 열거나 앱이 앞으로 올 때 `GET /drafts`로 서버 목록을 받아 합친다. 로컬에서 고치지 않은 초안만 서버 내용으로 바꾸고, 서버에 없는 깨끗한 초안은 지운다. 편집 중인 초안은 건드리지 않는다.

### 완료

1. 동기화가 돌고 있으면 끝나길 기다리고, 새 동기화를 막는다.
2. `completion_id`가 없으면 만들어 로컬 DB에 먼저 저장한다. 응답을 못 받고 재시도할 때 같은 값을 써야 하기 때문이다. 완료 전에 내용을 고치면 이 값을 버린다.
3. 사진을 올리고 `POST /drafts/:id/complete`를 보낸다.
4. 201 또는 200이면 로컬 초안을 지우고 일기·요약을 캐시에 넣은 뒤 완료 화면으로 간다.
5. 409 `duplicate_day`면 "오늘은 이미 일기를 작성했어요. 이 글은 임시저장 목록에 보관했어요". 409 `conflict`·`completed_elsewhere`면 갈래를 만들고 "다른 기기의 변경이 있어요".
6. 네트워크 오류면 `GET /diaries/:id`로 확인해서 `completion_id`가 같으면 성공으로 처리한다.

## 4. 사진

- 고를 때 `expo-image-picker`, 줄일 때 `expo-image-manipulator`로 WebP로 바꾼다. 긴 변 기준 크기는 지금 앱의 압축 설정을 따른다.
- 압축한 파일의 SHA-256을 계산하고 `POST /uploads` → 서명 URL로 R2에 PUT.
- 편집기(웹뷰)는 로컬 사진을 `file://`로 보여 준다. iOS는 `allowingReadAccessToURL`, Android는 `allowFileAccess`를 사진 폴더 범위로 켠다.
- 한 글에 사진 10장까지. 지금과 같다.

## 5. 편집기와 읽기

- 시험판의 `QuillEditor`(웹뷰 안의 Quill 2)와 `Toolbar`, 읽기용 `DeltaView`(네이티브 렌더링)를 가져온다.
- 본문 형식은 시험판의 `Op[]`(Quill Delta)를 그대로 쓰고, 서버에는 JSON으로 저장한다. 옛 형식 처리는 이전 스크립트가 끝내므로 앱에는 옛 형식을 읽는 코드가 없다.
- 평문 추출, 글자 수, 사진 수 계산은 `shared`로 옮겨 서버와 같이 쓴다.

## 6. 로그인

- Google: `@react-native-google-signin/google-signin`. 기존 웹 클라이언트 ID를 `webClientId`로, iOS 클라이언트 ID를 `iosClientId`로 넣어 ID 토큰을 받는다. 설정 방법은 라이브러리 문서로 확인한다.
- Apple: `expo-apple-authentication`. 원본 nonce를 만들어 SHA-256 값을 Apple에 보내고, 원본은 서버에 보낸다. iOS에서만 버튼을 보인다.
- 로그인 오류는 지금처럼 제공자·단계·오류 코드를 Sentry에 남긴다.

## 7. 알림

- `expo-notifications`로 매일 같은 시각에 기기 안 알림을 예약한다. 설정 화면에서 켜기·끄기, 시간 변경, 테스트 알림.
- 알림을 누르면 `/write`로 간다. 앱이 꺼져 있을 때와 켜져 있을 때 모두 확인한다.
- 처음 실행할 때 예약된 알림을 모두 지우고 다시 예약한다. Flutter 앱이 예약해 둔 알림이 남아 두 번 울리는 것을 막는다.

## 8. 홈 위젯

`expo-widgets`는 SDK 58에서 iOS만 지원하고 Expo UI로 새로 그려야 해서 쓰지 않는다. 지금의 Swift·Kotlin 위젯을 그대로 옮긴다.

- iOS: `targets/widget/`에 지금 Swift 코드를 두고 config plugin으로 위젯 확장 타깃을 만든다. 후보는 `@bacons/apple-targets`. App Group은 지금 값(`group.com.example.tradeDiary`)을 쓴다.
- Android: config plugin으로 위젯 receiver, 레이아웃, 설정 XML, 지금 Kotlin 코드를 넣는다.
- 데이터: 앱이 `widget.json` 파일 하나를 쓴다. iOS는 App Group 공유 폴더(`Paths.appleSharedContainers`), Android는 앱 `files` 폴더. 내용은 `GET /me/summary` 응답과 닉네임, 로그인 여부다. 위젯은 지금처럼 UserDefaults·SharedPreferences의 키를 읽는 대신 이 파일을 읽도록 고친다. 네이티브 쪽 변경은 읽는 부분만이다.
- 갱신: 로컬 Expo 모듈 `potato-native`의 `reloadWidgets()`가 iOS `WidgetCenter.reloadAllTimelines()`, Android `AppWidgetManager` 갱신을 부른다. 완료, 로그인, 로그아웃, 앱 복귀 때 부른다.

## 9. 측정 이벤트

- `track(name, props)`는 `event_outbox`에 넣기만 한다. 앱이 앞으로 오거나 30초마다 50개씩 `POST /events`로 보내고, 성공한 것만 지운다.
- 이벤트 이름과 속성 타입은 `shared`의 Zod 스키마에서 가져온다.
- 설치 ID는 처음 실행 때 만들어 `kv`에 둔다.

## 10. 옛 앱에서 넘어온 데이터

같은 번들 ID의 업데이트라 Flutter 앱이 남긴 파일이 그대로 있다. 로그인 직후 한 번 실행한다.

| 무엇 | 옛 위치 | 처리 |
| --- | --- | --- |
| 초안 | iOS `Library/Application Support/drafts/{userId}/drafts.json`, Android `files/drafts/{userId}/drafts.json` | 읽어서 `dirty`인 것과 서버에 없는 것을 새 저장소로 넣는다. 사진은 새 폴더로 복사한다 |
| 알림 설정 | iOS UserDefaults, Android `FlutterSharedPreferences`의 `flutter.` 접두사 키 | `potato-native`의 `readLegacyPreferences()`로 읽어 `kv`에 넣고 알림을 다시 예약한다 |
| 첫 실행 가이드·완료 화면 제안 표시 여부 | 같은 곳 | 같은 방식으로 옮긴다 |

- 사용자 ID를 그대로 옮기므로 폴더 이름의 `userId`가 새 계정 ID와 같다.
- 옛 본문은 옛 형식이므로 가져올 때 `shared`의 `migrateContent`를 거친다.
- 옛 파일은 지우지 않고 `kv`에 가져오기 완료만 기록한다. 다음 업데이트에서 정리한다.
- 정확한 옛 경로와 설정 키 이름은 첫 개발 빌드를 옛 앱 위에 설치해서 확인한다.

## 11. 빌드와 출시

- `eas.json` 프로필: `development`(개발 빌드), `preview`(내부 배포), `production`.
- 번들 ID는 iOS `com.example.tradeDiary`, Android `com.jihyuk.potatodiary`로 지금과 같다.
- 서명: Android 기존 업로드 키스토어를 EAS에 올린다. iOS는 EAS가 배포 인증서와 프로필을 관리하게 하되, 위젯 확장 번들 ID와 App Group 권한이 포함되는지 확인한다.
- 버전: 2.0.0. 빌드 번호는 EAS 원격 관리로 두고 시작 값을 40 이상으로 맞춘다. 직전 Flutter 빌드는 39다.
- 제출: Android는 production 트랙에 `draft`로 올리고, iOS는 승인 후 수동 출시로 둔다. 전환하는 날 직접 출시한다.
- Sentry: `@sentry/react-native`와 Expo 플러그인. EAS 빌드에서 소스맵을 올린다.
- OTA(`eas update`)는 1단계에선 쓰지 않는다. 전환 직후 문제를 가리기 어려워진다. 출시가 안정되면 정한다.
