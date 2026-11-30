# DailyPod (PBL 팀 프로젝트)

AirPods의 머리 움직임 센서로 공부 중 졸음(꾸벅임)을 감지해서 깨워 주는 iOS 앱이에요. 앱 코드는 `AirPodsProMotion/DailyPod/`에 있고, 아래 "AirPodsPro-Motion-Sampler"는 이 프로젝트의 바탕이 된 원본 샘플이에요.

## DailyPod 실행 방법

필요한 것
 - Mac + Xcode 26 이상, **iOS 26.1 이상 iPhone** (알람키트 때문에 필요해요. 시뮬레이터에서는 AirPods 센서가 없어서 감지가 안 돼요)
 - 머리 움직임 센서를 지원하는 AirPods (AirPods Pro, AirPods 3세대, AirPods Max 등)

순서
 1. `AirPodsProMotion.xcodeproj`를 Xcode로 열어요.
 2. 왼쪽에서 프로젝트 > **Signing & Capabilities**로 가요.
 3. **Team**을 본인 Apple ID로 바꿔요. (무료 계정도 돼요)
 4. **Bundle Identifier**를 아무도 안 쓸 만한 값으로 바꿔요. 예: `com.본인이름.dailypod`
 5. iPhone을 케이블로 연결하고 실행(▶)해요.
 6. 처음 실행할 때 "신뢰할 수 없는 개발자"가 뜨면 iPhone의 설정 > 일반 > VPN 및 기기 관리에서 본인 계정을 신뢰해요.
 7. 앱을 켜면 모션, 알람, 위치, 알림 권한을 물어봐요. **모션, 알람, 위치는 모두 허용**하고 **AirPods를 연결**해야 모니터링을 시작할 수 있어요.

참고
 - 무료 개발자 계정은 설치한 지 **7일이 지나면 앱이 안 켜져요.** 그럴 때는 Xcode에서 다시 실행해 주세요.
 - 화면을 꺼도 감지가 계속되도록 위치 권한과 백그라운드 오디오를 써요. 모니터링 중에는 배터리를 조금 더 써요.
 - 테스트용 실행 인자로 `-dp-fast`를 주면 추가 탐지가 1분, 미동 판정이 30초로 줄어요. (Xcode > Product > Scheme > Edit Scheme > Run > Arguments)

## 단위 테스트 (XCTest)

Swift의 단위 테스트 도구인 **XCTest**를 써요. Xcode에 들어 있어서 따로 설치할 게 없어요. 테스트 파일은 `AirPodsProMotionTests/` 폴더에 있어요.

| 테스트 파일 | 테스트 대상 | 내용 |
|---|---|---|
| `NodDetectorTests.swift` | `DailyPod/NodDetector.swift` | 꾸벅임 판정 (18도 이상 앞으로 숙였다가 8도 이내로 돌아오면 1회, 뒤·좌·우는 제외, 2분 안에 4회면 졸음) |
| `MovementDetectorTests.swift` | `DailyPod/MovementDetector.swift` | 추가 탐지의 움직임 판정 (가속도 0.06g, 자세 변화 6도, 비교 간격 기본 20ms) |
| `StretchMissionTests.swift` | `DailyPod/StretchMission.swift` | 스트레칭 미션 단계, 목표 각도, 안내 문구 |
| `NapTimeTests.swift` | `DailyPod/NapTime.swift`, `DailyPod/DailyPodSettings.swift` | 쪽잠 시간 1~60분 보정, 시간 표시(MM:SS), 설정값 범위·시간 문구·저장값 이전 |
| `DailyPodSessionTests.swift` | `DailyPod/DailyPodSession.swift` | 상태 전환 흐름 (모니터링, 1차 알림, 추가 탐지, 스트레칭 미션, 쪽잠, 연결 끊김). 시각을 직접 넣어 기다리지 않고 시험 |

실행 방법
 - Xcode에서 `Cmd + U`를 눌러요. (왼쪽 테스트 탐색기에서 개별 실행도 돼요)
 - 터미널에서는 아래처럼 실행해요. 시뮬레이터 이름은 본인 환경에 맞게 바꿔요.

```bash
xcodebuild -project AirPodsProMotion.xcodeproj -scheme AirPodsProMotion \
  -destination 'platform=iOS Simulator,name=iPhone 16' test
```

테스트 규칙: 클래스는 `XCTestCase`를 상속하고, 함수 이름은 `test`로 시작해요. 결과는 `XCTAssertEqual(실제값, 예상값)`, `XCTAssertTrue(...)`처럼 판별해요. 테스트 타깃의 Team과 Bundle ID(`...tests`)도 본인 걸로 바꿔야 해요.

---

# AirPodsPro-Motion-Sampler

Code Examples of CMHeadphoneMotionManager in CoreMotion.

## Requirements 
 - Xcode: 12.0+
 - iOS  : 14.0+
 - iPhone, iPad (*1)
 - AirPods Pro(1st or 2nd generation) / AirPods Max / AirPods(3rd generation) or Beats Fit Pro

<small>*1: iPod Touch (7th generation) is not supported.</small>  
<small>*2: The necessary sensors are included, so it should work.</small>

## How To Build
Open ```AirPodsProMotion.xcodeproj``` on Xcode12 or later, then connect your iPhone or iPad to build it.  

 
## Contents
 
 |  <center> Infomation View </center> |  <center>Rotate the Cube <br> By Head Motion </center> | <center>Table scrolling <br> By Head Motion </center> | <center> Export motion data to CSV </center>|  
 | ---- | ---- | ---- | ---- |  
 |  <center> ![](README_resources/info.gif)　</center> | <center> ![](README_resources/move.gif) 　</center> | <center>　![](README_resources/table.gif)　</center> | <center>　![](README_resources/export.gif)　</center> |  




- infomation View   
Displays the information (```CMDeviceMotion```) obtained from AirPodsPro.

- Rotate the Cube By Head Motion  
The cube rotates in sync with the orientation of the face.

- Tabel scrolling By Head Motion  
Move the face up and down to scroll the TableView.  
We don't use any hands at all.

- Export motion data to CSV  
Export the motion data acquired from AirpodsPro as a CSV file.  
You can check the data by using a ```file App```.  
For more information, a CSV file is stored in the 'Files App > On My iPhone > AirPodsPro' directory.

  
## Reference
 - [Apple Developer Documentation](https://developer.apple.com/documentation/coremotion/cmheadphonemotionmanager)


## Author
 Yoshio Tsukuda  
 - [HP](https://tukuyo.net/)
 - [Twitter](https://twitter.com/tukutuku_tukuyo)
