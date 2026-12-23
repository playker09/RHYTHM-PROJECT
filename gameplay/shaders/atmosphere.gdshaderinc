// 무대 공통 대기: 일식에서 번지는 빛 + 지평선 안개. 하늘과 구조물(먼 곳)이 같은 함수를 써서 이음매 없이 묻힌다.
const float ECLIPSE_R = 0.1;           // 일식 반지름 (라디안)
uniform float lift = 0.0;              // 일식을 지평선(소실점)에서 이만큼 올린다 (라디안). 무대와 길이 같은 값을 써야 한다
const int SPECTRUM_BARS = 28;           // SongSpectrum.BARS 와 같은 값
uniform float spectrum[SPECTRUM_BARS];  // 소리 크기 (0 = 낮은 소리). 코로나 빛살의 길이가 된다
uniform float spectrum_amount = 0.0;
uniform vec2 bead = vec2(0.58, 0.815);  // 테두리에서 햇빛이 새어 나오는 점의 방향. Stage 가 천천히 움직인다
uniform float bead_power = 1.0;
uniform float drift = 0.0;              // 흐른 시간 (초). 빛살이 천천히 일렁인다
uniform float reveal = 0.0;             // 결과 화면: 달이 비켜나며 해가 드러난 정도 0~1. 빛도 밤에서 새벽으로 바뀐다
// atmo_hash 를 미리 계산해 둔 표 (Lattice.texture()). 픽셀마다 난수를 다시 계산하지 않으려고 쓴다. 이 파일을 쓰는 머티리얼은 꼭 넣어야 한다
uniform sampler2D lattice : repeat_enable, filter_nearest;
const float LATTICE_SIZE = 256.0;       // Lattice.SIZE 와 같은 값
const vec3 TONE_L = vec3(0.145, 0.089, 1.0);
const vec3 TONE_R = vec3(1.0, 0.055, 0.296);

vec3 eclipse_dir() {
	return normalize(vec3(0.0, lift, -1.0));
}

// 일식 중심에서 벌어진 각도
float eclipse_angle(vec3 dir) {
	return acos(clamp(dot(dir, eclipse_dir()), -1.0, 1.0));
}

// 일식 둘레로 휘는 공간: 먼 구조물이 원반과 겹치지 않고 테두리 바깥으로 비켜 둘러싼다. 가까운 것은 그대로다.
vec3 lens(vec3 p, vec3 cam) {
	vec3 r = p - cam;
	float d = max(length(r), 0.001);
	vec3 u = r / d;
	vec3 f = eclipse_dir();
	float a = eclipse_angle(u);
	float w = smoothstep(22.0, 75.0, d) * (1.0 - smoothstep(0.5, 1.2, a));
	float e = ECLIPSE_R * 1.16;
	float a2 = sqrt(a * a + e * e * w);
	vec3 side = u - f * dot(u, f);
	return cam + d * (side / max(length(side), 0.00001) * sin(a2) + f * cos(a2));
}

// 정수 좌표용 난수. sin 을 쓰는 흔한 방식은 이웃 칸에서 같은 점을 계산해도 반올림이 달라 빛살에 칼로 자른 듯한 경계가 생긴다
float atmo_hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p + 0.5)));
	uint h = q.x * 1597334677u ^ q.y * 3812015801u;
	h = (h ^ (h >> 15u)) * 2246822519u;
	h = (h ^ (h >> 13u)) * 3266489917u;
	return float((h ^ (h >> 16u)) >> 8u) / 16777215.0;
}

float atmo_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 h = textureGather(lattice, (i + 1.0) / LATTICE_SIZE);      // 네 모서리를 한 번에: x (0,1), y (1,1), z (1,0), w (0,0)
	return mix(mix(h.w, h.z, f.x), mix(h.x, h.y, f.x), f.y);
}

// Mobile 렌더러의 3D 화면은 색마다 10비트(0~2)라 어두운 그라데이션에 띠가 생긴다. 한 칸 크기의 고정된 노이즈로 경계를 흩는다
vec3 dither(vec3 c, vec2 px) {
	float n = fract(52.9829189 * fract(dot(floor(px), vec2(0.06711056, 0.00583715))));
	return max(c + (vec3(n, fract(n + 0.33), fract(n + 0.67)) - 0.5) * (2.0 / 1023.0), vec3(0.0));
}

// 길이 일식 테두리에서 끝나게 하는 마스크. 원반 안 = 0
float rim_mask(vec3 p, vec3 cam) {
	float a = eclipse_angle(normalize(p - cam));
	return smoothstep(ECLIPSE_R * 0.99, ECLIPSE_R * 1.12, a);
}

// 이 방향의 소리 크기: 꼭대기 = 낮은 소리, 양옆으로 대칭으로 내려가며 높은 소리. 노트가 나타나는 아래쪽은 0.
float sound_at(vec2 ray) {
	if (spectrum_amount <= 0.001) {
		return 0.0;
	}
	float t = acos(clamp(ray.y, -1.0, 1.0)) / 2.4 * float(SPECTRUM_BARS - 1);
	int i = clamp(int(t), 0, SPECTRUM_BARS - 2);
	float v = mix(spectrum[i], spectrum[i + 1], smoothstep(0.0, 1.0, clamp(t - float(i), 0.0, 1.0)));
	return v * smoothstep(-0.75, -0.25, ray.y) * spectrum_amount;
}

vec3 atmo_tone(vec3 dir) {
	float x = clamp(dir.x * 1.6 + 0.5, 0.0, 1.0);
	return mix(mix(TONE_L, TONE_R, x), mix(vec3(0.42, 0.13, 0.62), vec3(1.0, 0.33, 0.13), x), reveal * 0.85);
}

// 별/성운을 뺀 하늘색. amount = 이 색이 화면에 섞이는 비율 (안개). 눈에 보이지 않을 만큼 옅은 코로나는 계산을 건너뛴다
vec3 atmosphere(vec3 dir, float pulse, float amount) {
	float a = eclipse_angle(dir);
	vec3 tone = atmo_tone(dir);
	float out_d = max(a - ECLIPSE_R, 0.0);
	// 방향(원 위의 점). 각도 대신 써서 이음매가 없다
	vec2 ray = dir.xy - eclipse_dir().xy * dot(dir, eclipse_dir());
	ray /= max(length(ray), 0.00001);
	// 햇빛이 새는 점(bead) 쪽이 두껍고 밝고 반대쪽은 실처럼 가늘다
	float toward = clamp(dot(ray, bead) * 0.5 + 0.5, 0.0, 1.0);
	float lit = mix(0.3, 1.0, pow(toward, 1.6));
	// 원반: 가장자리 안쪽에 비치는 아주 옅은 빛으로 평평한 구멍이 아니라 둥근 천체로 보이게 한다
	vec3 disc = tone * (0.004 + 0.05 * pow(clamp(a / ECLIPSE_R, 0.0, 1.0), 9.0)) * lit;
	if (a <= ECLIPSE_R - 0.0012) {
		return disc;
	}
	float front = smoothstep(-0.3, 0.6, -dir.z);
	vec3 c = mix(vec3(0.0012, 0.001, 0.004), vec3(0.006, 0.004, 0.018), exp(-abs(dir.y) * 3.0));
	float low = mix(0.35, 1.0, smoothstep(-0.13, 0.03, dir.y));                      // 길과 노트가 지나는 아래쪽은 어둡게
	c += tone * exp(-out_d * 5.5) * (0.045 + pulse * 0.004) * low;
	c += tone * exp(-abs(dir.y) * 7.0) * 0.022 * front;                              // 지평선 안개
	c += mix(tone, vec3(1.0, 0.9, 1.0), 0.35) * exp(-out_d * 15.0) * 0.045 * low;            // 원반 둘레의 짙은 빛
	if (amount * exp(-out_d * 11.0) < 0.001) {
		return c;
	}
	// 코로나와 흰 테두리: 먼 구조물이 묻힌 자리에도 끊기지 않게 여기서 그린다
	vec3 hot = mix(tone, vec3(1.0, 0.94, 1.0), 0.6);
	// 코로나: 큰 꽃잎 모양으로 길이가 다르고, 그 안에 가는 결이 있다. 플레이 중에는 빛살이 소리에 맞춰 길어졌다 짧아진다
	vec2 flow = vec2(drift * 0.021, -drift * 0.016);
	float petal = smoothstep(0.25, 0.8, atmo_noise(ray * 1.9 + vec2(11.3, 5.6) + flow));
	float fine = atmo_noise(ray * 17.0 + vec2(37.2, 23.4) + flow * 3.0) * 0.6 + atmo_noise(ray * 41.0 + vec2(3.1, 71.0) - flow * 4.0) * 0.4;
	float own = smoothstep(0.3, 0.75, atmo_noise(ray * 23.0 + vec2(5.2, 19.7)));          // 빛살마다 뻗는 정도가 다르다
	float sound = sound_at(ray);
	float streak = mix(1.0, 0.35 + fine * 1.3, smoothstep(0.0, 0.03, out_d));
	float reach = 1.0 / mix(44.0, 15.0, petal);
	reach *= mix(1.0, 0.75, spectrum_amount) + sound * 0.6;
	c += mix(tone, hot, 0.35) * exp(-out_d / reach) * (0.13 + pulse * 0.03) * low * streak;
	// 소리 빛살: 끝이 어디인지 보이도록 거의 고르게 밝다가 끝에서 스러진다. 길이 = 그 방향의 소리 크기.
	// 밝기는 소리에 따라 거의 바꾸지 않는다: 밝기까지 출렁이면 번쩍여서 눈이 아프다
	float span = ECLIPSE_R * (0.06 + sound * (0.45 + 1.25 * own));
	float beam = out_d / span;
	c += mix(tone, hot, 0.25) * exp(-beam * beam * 1.6) * smoothstep(0.0, 0.3, sound) * (0.03 + 0.1 * own) * (0.55 + fine * 0.8) * low;
	// 테두리: 안쪽은 칼같이 끊기고 바깥으로만 번진다
	float rim = exp(-out_d * mix(900.0, 330.0, toward * toward)) * lit;
	float edge = smoothstep(ECLIPSE_R - 0.0012, ECLIPSE_R, a);
	c += hot * rim * (1.0 + pulse * 0.12) * mix(0.55, 1.0, low);
	// 새어 나오는 햇빛: 작은 핵 + 테두리를 따라 번지는 빛 + 핵에서 갈라져 나와 천천히 도는 가는 빛살
	vec2 leak = (ray * a - bead * ECLIPSE_R) / ECLIPSE_R;
	float l = length(leak);
	vec2 ld = leak / max(l, 0.0001);
	float glint = 0.0;
	if (l < 2.0) {                         // 더 멀면 exp(-l * 4.2) 가 0 이나 마찬가지다
		glint = atmo_noise(ld * 4.0 + vec2(drift * 0.17, drift * 0.11)) * 0.5 + atmo_noise(ld * 11.0 + vec2(-drift * 0.23, drift * 0.19)) * 0.5;
		glint = pow(smoothstep(0.3, 0.85, glint), 2.0);
	}
	float along = exp(-(1.0 - dot(ray, bead)) * 28.0) * exp(-out_d * 260.0);
	c += vec3(1.0, 0.95, 1.0) * (exp(-l * l * 420.0) * 1.3 + along * 0.4) * bead_power;
	c += hot * (exp(-l * 9.0) * 0.12 + glint * exp(-l * 4.2) * 0.28) * bead_power;
	// 드러난 해: 달 뒤에서 bead 쪽으로 비켜 나온 초승달 모양
	if (reveal > 0.001) {
		float sd = (length(ray * a - bead * ECLIPSE_R * 0.15 * reveal) - ECLIPSE_R * 0.985) / ECLIPSE_R;
		float toward_sun = smoothstep(0.1, 0.97, dot(ray, bead));                  // 한가운데는 희고 양 끝으로 갈수록 주황으로 식는다
		vec3 day = mix(vec3(0.95, 0.36, 0.16), vec3(1.7, 1.42, 1.08), toward_sun);
		day *= mix(0.72, 1.0, smoothstep(0.0, 0.09, -sd));                         // 해의 가장자리는 조금 어둡다
		c += vec3(1.0, 0.6, 0.36) * exp(-max(sd, 0.0) * 9.0) * toward_sun * 0.3 * reveal;
		c = mix(c, day, smoothstep(0.008, -0.008, sd));
	}
	return mix(disc, c, edge);
}
