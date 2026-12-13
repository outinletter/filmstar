# FilmStar

## 개요·기술 스택
- 사진 한 장에 자체 이름의 필름 효과 14종을 적용해 원본과 비교·편집·저장하는 앱 (iOS 18+, iPhone 전용)
- SwiftUI, Observation, Swift 6, Core Image. 저장은 UserDefaults(레시피·배열 크기)만
- 외부 의존성·네트워크 없음. 앱 + 공유 확장

## 폴더 구조
- `App/` 앱 진입점·첫 화면 · `ShareExtension/` 공유 확장
- `Shared/` 필름 엔진, 화면, 문구 (두 타깃 공용)
- `Config/` Info.plist · `Tests/`, `UITests/` · `tools/` 생성 스크립트

## 규칙
- 문구는 `tools/strings.py`를 고치고 실행해 xcstrings를 다시 만든다 (직접 편집 금지)
- 프로젝트 파일은 `tools/project.py`가 생성한다. 폴더 동기화 그룹이라 파일 추가는 생성만 하면 됨
- 필름 이름·색감 값은 `Shared/Film.swift`에만 둔다
- Bundle ID는 `com.addvalue.filmboard` (공유 확장 `.share`)

## 명령어
- 스킴 `FilmStar`
- 컴파일 확인: `xcodebuild -project FilmStar.xcodeproj -scheme FilmStar -destination 'generic/platform=iOS' -derivedDataPath build -quiet CODE_SIGNING_ALLOWED=NO build-for-testing`

## 빌드 넘버 / 배포 규칙

- TestFlight 업로드 또는 App Store 심사 신청 시를 제외하고는 빌드 넘버(CFBundleVersion / CURRENT_PROJECT_VERSION)를 올리지 않는다.
- 일반 작업 후에는 빌드 넘버를 그대로 둔 채 GitHub에 푸시하고 아이폰에 설치한다.
