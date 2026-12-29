// 리듬게임 컨트롤러 (Arduino Leonardo)
//   버튼 4개  -> 키보드 A S D F
//   슬라이더  -> 조이스틱 축 하나. "얼마나 움직였는지"가 아니라 "지금 어디 있는지"를 보낸다.
//               왼쪽 끝 = 게임 화면 왼쪽 끝, 오른쪽 끝 = 오른쪽 끝.
//
// 양 끝에서 읽히는 값을 재려면: 올린 뒤 시리얼 모니터(115200)를 열고 슬라이더와 버튼을 움직여 본다.
#include <HID.h>
#include <Keyboard.h>

// ---------------- 내 컨트롤러에 맞게 고칠 곳 ----------------
const uint8_t SLIDER_PIN = A0;                 // 슬라이더 가운데 단자(와이퍼)가 꽂힌 핀
const uint8_t BUTTON_PINS[4] = {4, 5, 6, 7};   // A, S, D, F 버튼 (C 와 NO 를 쓰고, 누르면 LOW). LED 배선은 여기에 연결하지 않는다
const int RAW_LEFT = 1015;                     // 왼쪽 끝에서 읽히는 값 (끝까지 닿게 7쯤 안쪽). 이 페이더는 왼쪽이 큰 값이다
const int RAW_RIGHT = 8;                       // 오른쪽 끝에서 읽히는 값 (7쯤 안쪽). 좌우가 반대면 두 값을 바꾼다
// ------------------------------------------------------------

const char KEYS[4] = {'a', 's', 'd', 'f'};
const unsigned long DEBOUNCE_MS = 8;           // 누른 순간 바로 보내고, 이 동안의 떨림은 무시한다
const int SAMPLES = 8;                         // 여러 번 읽어 평균 (약 1ms)
const int AXIS_MAX = 4095;
const int JITTER = 5;                          // 이보다 작은 흔들림은 보내지 않는다 (전체의 약 0.1%)

const uint8_t REPORT_ID = 3;                   // 1 = 마우스, 2 = 키보드가 쓰는 번호
static const uint8_t DESCRIPTOR[] PROGMEM = {
  0x05, 0x01,              // Usage Page (Generic Desktop)
  0x09, 0x04,              // Usage (Joystick)
  0xA1, 0x01,              // Collection (Application)
  0x85, REPORT_ID,         //   Report ID
  0x09, 0x01,              //   Usage (Pointer)
  0xA1, 0x00,              //   Collection (Physical)
  0x09, 0x30,              //     Usage (X)
  0x15, 0x00,              //     Logical Minimum (0)
  0x26, 0xFF, 0x0F,        //     Logical Maximum (4095)
  0x75, 0x10,              //     Report Size (16)
  0x95, 0x01,              //     Report Count (1)
  0x81, 0x02,              //     Input (Data, Variable, Absolute)
  0xC0,                    //   End Collection
  0xC0                     // End Collection
};

struct SliderHid {
  SliderHid() {
    static HIDSubDescriptor node(DESCRIPTOR, sizeof(DESCRIPTOR));
    HID().AppendDescriptor(&node);
  }
  void send(uint16_t v) { HID().SendReport(REPORT_ID, &v, sizeof(v)); }
} slider;

bool pressed[4] = {false, false, false, false};
unsigned long changedAt[4] = {0, 0, 0, 0};
int lastPos = -1;

void setup() {
  for (uint8_t i = 0; i < 4; i++) pinMode(BUTTON_PINS[i], INPUT_PULLUP);
  Serial.begin(115200);
  Keyboard.begin();
}

void readButtons() {
  unsigned long now = millis();
  for (uint8_t i = 0; i < 4; i++) {
    bool down = digitalRead(BUTTON_PINS[i]) == LOW;
    if (down == pressed[i] || now - changedAt[i] < DEBOUNCE_MS) continue;
    pressed[i] = down;
    changedAt[i] = now;
    if (down) Keyboard.press(KEYS[i]);
    else Keyboard.release(KEYS[i]);
  }
}

void readSlider() {
  long sum = 0;
  for (int i = 0; i < SAMPLES; i++) sum += analogRead(SLIDER_PIN);
  long pos = (sum - (long)RAW_LEFT * SAMPLES) * AXIS_MAX / ((long)(RAW_RIGHT - RAW_LEFT) * SAMPLES);
  pos = constrain(pos, 0L, (long)AXIS_MAX);
  bool atEnd = pos == 0 || pos == AXIS_MAX;    // 끝에서는 정확히 끝 값을 보낸다
  if (pos == lastPos || (!atEnd && lastPos >= 0 && abs(pos - lastPos) < JITTER)) return;
  lastPos = pos;
  slider.send((uint16_t)pos);
}

// 시리얼 모니터를 열었을 때만: 아날로그 핀 값과 눌린 버튼
void printStatus() {
  static unsigned long last = 0;
  if (millis() - last < 200 || !Serial) return;
  last = millis();
  const uint8_t pins[6] = {A0, A1, A2, A3, A4, A5};
  for (uint8_t i = 0; i < 6; i++) {
    Serial.print('A'); Serial.print(i); Serial.print('='); Serial.print(analogRead(pins[i])); Serial.print(' ');
  }
  Serial.print(" pos="); Serial.print(lastPos); Serial.print(" buttons=");
  for (uint8_t i = 0; i < 4; i++) Serial.print(pressed[i] ? KEYS[i] : '-');
  Serial.println();
}

void loop() {
  readButtons();
  readSlider();
  printStatus();
}
