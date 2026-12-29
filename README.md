# ArcDock

ArcDock은 macOS 화면 오른쪽 가장자리에서 불러오는 원형 도구 패널입니다. 화면 가장자리로 포인터를 가져가 패널을 열고, 휠이나 설정한 키보드 단축키로 도구를 선택할 수 있습니다. 메뉴 막대에서도 패널과 설정을 열 수 있습니다.

자주 쓰는 작은 유틸리티를 한곳에서 바로 실행하는 것이 목적입니다. 도크에는 최대 16개 도구를 배치할 수 있으며, 설정에서 순서와 슬롯을 바꾸고 추가 도구를 배치할 수 있습니다.

## 핵심 기능

- 스포이드, 스크린샷, 클립보드, 픽셀 측정기, 화면 확대기
- 메트로놈, 단위 변환기, 화면 켜짐 유지
- 폰트 식별기, QR 코드 생성기, 서식 제거기, 이미지 글자 추출(OCR)
- Wi-Fi 정보, Base64 변환기, Unix 시간 변환기, 빠른 메모
- 비밀번호 생성기, JSON 서식 지정기
- 표시 언어와 화면 모드, 스크롤 동작, 단축키, 도구 슬롯 설정

## 아키텍처와 디렉터리 구조

SwiftUI와 AppKit으로 만든 macOS 메뉴 막대 앱이며, Swift Package Manager(SwiftPM)로 빌드합니다. 공통 도크 상호작용과 기하 계산은 앱 타깃과 분리된 `ArcDockCore` 라이브러리에 있습니다. 도구 구현은 공통 `ToolProtocol`을 따르고 `ToolRegistry`에서 앱에 등록됩니다.

```text
ArcDock/
├── App/                 앱 시작, 메뉴 막대/도크, 설정, 도구 레이아웃 및 등록
├── Core/                도크 기하 계산과 상호작용 상태 모델 (ArcDockCore)
├── Resources/ko.lproj/  한국어 문자열 리소스
├── Shared/              도구 프로토콜, 실행 컨텍스트, 현지화 및 공유 설정
└── Tools/               기능별 도구 타입과 SwiftUI 화면
Tests/Unit/              ArcDockCore 단위 테스트
scripts/run-app.sh       앱 번들을 만들고 실행하는 로컬 스크립트
Package.swift            SwiftPM 제품, 타깃, 플랫폼 및 리소스 설정
Info.plist               macOS 앱 번들 메타데이터 및 권한 설명
LICENSE                  MIT 라이선스 전문
```

도구를 추가하려면 `ArcDock/Tools/<ToolName>/`에 구현을 만들고 `ArcDock/App/ToolRegistry.swift`의 `tools` 배열에 등록합니다. 각 도구는 고정된 고유 `id`, 표시용 `title`과 `symbol`을 제공해야 합니다. 크기 조정 규칙이 필요한 도구는 `ArcDock/App/DockPanelLayout.swift`에 추가합니다. 도크 슬롯은 최대 16개이고, 나머지 등록 도구는 설정의 추가 도구 목록에서 배치할 수 있습니다.

## 사전 요구사항 및 설치

- macOS 14 이상
- Swift 5.9 이상을 포함하는 Xcode 또는 Swift 툴체인
- 별도의 패키지 매니저 설치나 외부 패키지 의존성은 필요하지 않습니다. 의존성은 `Package.swift`에 선언되어 있지 않습니다.

저장소를 받은 다음 저장소 루트에서 빌드합니다.

```sh
git clone https://github.com/CDEN5945/ArcDock.git
cd ArcDock
swift build
```

## 환경 변수와 macOS 권한

빌드, 실행, 테스트에 필요한 환경 변수는 없습니다. 설정과 도구 데이터는 코드에서 `UserDefaults`를 통해 관리합니다.

Wi-Fi 정보 도구에서 연결된 네트워크 이름과 BSSID를 조회하려면 macOS 위치 서비스 권한이 필요합니다. 앱에서 권한 요청이 표시되면 허용하세요. 권한이 거부된 경우 시스템 설정의 개인정보 보호 및 보안 > 위치 서비스에서 ArcDock 권한을 확인할 수 있습니다. 다른 도구에는 README 기준으로 별도 환경 변수 설정이 없습니다.

스크린샷과 화면 확대기는 화면 캡처 기능을 사용합니다. macOS에서 화면 기록 권한을 요청하면 허용해야 캡처 내용을 볼 수 있습니다.

## 사용법

### 로컬 실행

SwiftPM으로 실행하거나, 앱 번들 스크립트를 사용할 수 있습니다.

```sh
swift run ArcDock
```

```sh
./scripts/run-app.sh
```

스크립트는 `swift build`를 실행하고 `.build/ArcDock.app`을 구성한 뒤 macOS에서 엽니다. 앱이 실행되면 화면 오른쪽 가장자리로 포인터를 이동해 도크를 열거나 메뉴 막대 아이콘을 사용하세요. 설정은 메뉴 막대의 **Settings**에서 열 수 있습니다.

### 빌드와 테스트

```sh
swift build
swift test
```

### 앱 번들 만들기

`./scripts/run-app.sh`가 실행 가능한 `.build/ArcDock.app`을 생성하고 엽니다. 현재 저장소에는 별도의 배포, 코드 서명, 공증 또는 릴리스 자동화 스크립트가 없습니다. 배포용으로 사용할 때는 배포 환경에 맞는 서명과 공증 절차를 별도로 구성해야 합니다.

## 기여 방법

변경 사항을 작은 단위로 나누고, 동작 변경에는 관련 테스트를 함께 추가해 주세요. 새 도구는 위의 도구 등록 절차에 따라 추가하고 `swift build`와 `swift test`로 확인한 뒤 GitHub에서 이슈나 Pull Request를 열어 주세요. 현재 저장소에는 별도의 `CONTRIBUTING.md`가 없습니다.

## 라이선스

ArcDock은 [MIT 라이선스](LICENSE)로 제공됩니다.
