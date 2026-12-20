# Turing Smart Screen 대시보드

[English](README.md) · [소개 페이지와 데모](https://pages.euiyun.com/turing-smart-screen/ko/)

3.5" USB-C 디스플레이(Turing / UsbMonitor, Rev. A, 320×480)에 Mac 상태와 AI 계정 사용량을 보여주는 가벼운 Swift 프로그램입니다. 외부 라이브러리 없이 메모리 10MB 안팎으로 동작합니다(센서를 읽는 macmon 제외).

<img src="docs/site/screen-4-ko.png" width="320" alt="대시보드 화면: 위쪽은 CPU·GPU·전력·메모리·디스크·네트워크, 아래쪽은 AI 계정 4개의 사용률">

(`--demo 4`로 만든 가짜 데이터입니다.)

| 영역 | 내용 |
|---|---|
| CPU | 사용률, 온도, 코어별 사용률, 60초 추이, CPU를 가장 많이 쓰는 앱 |
| 카드 6개 | GPU, 전력, 메모리, 디스크, 네트워크 받기/보내기 |
| AI 사용% (선택) | 계정별 5시간·주간 사용률과 마지막 수집 시각 |

계정 수에 따라 배치가 자동으로 바뀝니다. AI 사용량을 쓰지 않으면 Mac 상태가 화면 전체를 채웁니다.

## 준비물

- Apple Silicon Mac, macOS 13 이상
- Swift: `xcode-select --install`
- [macmon](https://github.com/vladkens/macmon): `brew install macmon` (0.8.2에서 확인)

Mac Studio(M4 Max)와 USB 시리얼 `USB35INCHIPSV2` 디스플레이에서 확인했습니다.

## 설치

```sh
./install.sh
```

빌드하고 LaunchAgent를 등록합니다. 로그인할 때 자동으로 시작되고, 비정상 종료되면 다시 시작됩니다. 코드나 plist를 고쳤을 때, 저장소 폴더를 옮겼을 때도 다시 실행하면 됩니다. 실행 파일이 `.build/`에 있으므로 이 폴더를 지우면 다시 설치해야 합니다.

방향과 밝기는 `com.geniuskey.turing-dashboard.plist`의 `--rotate`(90 또는 270), `--brightness`(0–100)에서 바꿉니다.

## 설정

설정은 저장소 밖의 `~/.config/turing-dashboard/config.json`에서 읽습니다. 파일이 없으면 Mac 상태만 표시합니다.

```sh
mkdir -p ~/.config/turing-dashboard
cp config.example.json ~/.config/turing-dashboard/config.json
```

| 항목 | 설명 |
|---|---|
| `title` | 왼쪽 위 이름. 생략하면 Mac 기종 |
| `language` | 화면 언어 `"en"` 또는 `"ko"`. 생략하면 시스템 언어 |
| `usageURL` | AI 사용량을 주는 주소. 생략하면 AI 영역을 숨김 |
| `accounts` | 표시할 계정과 순서. 생략하면 받은 계정을 모두 표시 |
| `accounts[].label` | ID 대신 표시할 이름. 한글 2자, 영문 4자 정도까지 보임 |

고친 뒤에는 아래의 재시작 명령을 실행합니다.

### AI 사용량 형식

이 프로그램은 로그인 정보를 다루지 않고, `usageURL`을 30초마다 읽기만 합니다. 다음 JSON을 돌려주는 서비스를 직접 준비하면 됩니다.

```json
{
  "updated_at": "2026-01-01T09:37:00+09:00",
  "accounts": [
    {
      "id": "cl1",
      "provider": "Claude",
      "five_hour": { "remaining": 88, "reset": "2026-01-01T14:00:00+09:00" },
      "weekly": { "remaining": 66, "reset": "2026-01-05T09:00:00+09:00" },
      "stale": false
    }
  ]
}
```

- `remaining`은 **남은** 비율(0–100)이고, 화면에는 사용한 비율로 바꿔 표시합니다. 모르는 값은 `null`로 두거나 생략합니다.
- `provider`가 `Claude`면 주황, `Codex`면 청록, 그 밖에는 보라로 표시합니다.
- `stale`이 `true`이거나, `updated_at`이 없거나 30분 넘게 지났거나, 연결이 끊기면 회색으로 표시합니다.
- 막대는 80%부터 노랑, 95%부터 빨강입니다.
- `reset`(선택, ISO 8601)은 해당 창이 초기화되는 시각입니다. 막대 위 흰색 눈금은 창에서 지나간 시간의 비율로, 사용량이 눈금 왼쪽이면 페이스 안입니다.
- 어느 한 창이라도 다 쓴 계정은 카드가 붉게, 제공자별로 더 빠듯한 창 기준 여유가 가장 많은 계정은 초록색으로 표시됩니다. 다음에 쓸 계정입니다. 그 계정도 80% 이상이면 초록색은 표시하지 않습니다.

## 관리

```sh
# 재시작
launchctl kickstart -k gui/$(id -u)/com.geniuskey.turing-dashboard

# 끄기 (다음 로그인 때 다시 시작)
launchctl bootout gui/$(id -u)/com.geniuskey.turing-dashboard

# 완전히 해제: 끈 다음 실행
rm ~/Library/LaunchAgents/com.geniuskey.turing-dashboard.plist
```

로그는 저장소 폴더의 `dashboard.log`에 남습니다.

## 개발

디스플레이 없이 화면을 이미지로 확인할 수 있습니다. `--demo`는 가짜 데이터를 쓰므로 공유할 캡처를 만들 때도 좋습니다.

```sh
swift run -c release turing-dashboard --demo 4 --preview preview.png
```

| 파일 (`Sources/TuringDashboard/`) | 역할 |
|---|---|
| `main.swift` | 옵션, 갱신 루프, 재연결 |
| `Config.swift` | 설정 파일, 기종 이름 |
| `Strings.swift` | 한국어·영어 화면 문구 |
| `Layout.swift` | 계정 수에 따른 배치 |
| `Dashboard.swift` | 그리기, 부분 갱신, 회전 |
| `Canvas.swift` | 글자·그래프 도구 |
| `Display.swift` | 디스플레이 시리얼 드라이버 |
| `Metrics.swift` | macmon·커널·`ps` 측정값 |
| `Usage.swift` | AI 사용량 읽기 |
| `Demo.swift` | 가짜 데이터 |

macmon의 전력 값은 약 10초마다 한 번씩 크게 튀는 경우가 있어, 최근 5개 값의 중앙값을 표시합니다.

## 라이선스

[GPL-3.0](LICENSE). 디스플레이 프로토콜은 [turing-smart-screen-python](https://github.com/mathoudebine/turing-smart-screen-python)(GPL-3.0)의 Rev. A 드라이버를 참고했습니다.
