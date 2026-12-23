shader_type canvas_item;
render_mode unshaded, blend_disabled;
// 대기 지도를 그린다 (Stage 의 작은 SubViewport, 프레임마다 한 번). 읽는 쪽과 좌표 약속은 atmosphere.gdshaderinc 의 atmosphere().
// 일식 둘레의 빛(테두리/코로나/빛살/새는 햇빛/안개)을 고칠 곳은 여기다.
#include "res://gameplay/shaders/atmosphere.gdshaderinc"
const int SPECTRUM_BARS = 28;           // SongSpectrum.BARS 와 같은 값
uniform float spectrum[SPECTRUM_BARS];  // 소리 크기 (0 = 낮은 소리). 코로나 빛살의 길이가 된다
uniform float spectrum_amount = 0.0;
uniform float bead_power = 1.0;
uniform float pulse = 0.0;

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

// ray = 일식 둘레의 방향, out_d = 테두리에서 벌어진 각도
vec3 glow(vec3 dir, vec2 ray, float out_d) {
	float a = ECLIPSE_R + out_d;
	vec3 tone = atmo_tone(dir);
	float toward = clamp(dot(ray, bead) * 0.5 + 0.5, 0.0, 1.0);
	float lit = atmo_lit(ray);
	float front = smoothstep(-0.3, 0.6, -dir.z);
	vec3 c = mix(vec3(0.0012, 0.001, 0.004), vec3(0.006, 0.004, 0.018), exp(-abs(dir.y) * 3.0));
	float low = mix(0.35, 1.0, smoothstep(-0.13, 0.03, dir.y));                      // 길과 노트가 지나는 아래쪽은 어둡게
	c += tone * exp(-out_d * 5.5) * (0.045 + pulse * 0.004) * low;
	c += tone * exp(-abs(dir.y) * 7.0) * 0.022 * front;                              // 지평선 안개
	c += mix(tone, vec3(1.0, 0.9, 1.0), 0.35) * exp(-out_d * 15.0) * 0.045 * low;            // 원반 둘레의 짙은 빛
	if (exp(-out_d * 11.0) < 0.001) {      // 눈에 보이지 않을 만큼 옅은 코로나는 계산을 건너뛴다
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
	return c;
}

void fragment() {
	float turn = UV.x * TAU;
	vec2 ray = vec2(cos(turn), sin(turn));
	float v = clamp((UV.y * MAP_ROWS - 0.5) / (MAP_ROWS - 1.0), 0.0, 1.0);
	float out_d = v * v * MAP_SPAN;
	vec3 f = eclipse_dir();
	vec3 side = normalize(vec3(ray, -ray.y * f.y / f.z));
	float a = ECLIPSE_R + out_d;
	COLOR = vec4(glow(f * cos(a) + side * sin(a), ray, out_d), 1.0);
}
