"""회랑 석재 표면 텍스처를 만든다 (이음매 없이 반복). 실행: uv run --no-project --with numpy --with pillow python tools/gen_stone.py
assets/textures/stone.png : RG = 노멀 xy, B = 높이(닳음/얼룩), A = 금과 파인 곳 (1 = 성함)"""
import numpy as np
from PIL import Image

N = 512
rng = np.random.default_rng(1122)


def spectrum(beta, lo, hi, stretch=(1.0, 1.0)):
    """주파수 lo~hi 의 반복 노이즈. stretch 로 한쪽 방향으로 늘인다."""
    f = np.fft.fftfreq(N) * N
    fx, fy = np.meshgrid(f * stretch[0], f * stretch[1])
    r = np.hypot(fx, fy)
    amp = np.where((r >= lo) & (r <= hi), 1.0 / np.maximum(r, 1.0) ** beta, 0.0)
    img = np.real(np.fft.ifft2(np.fft.fft2(rng.normal(size=(N, N))) * amp))
    return (img - img.mean()) / img.std()


def worley(count):
    """가장 가까운 두 점까지의 거리 차 (0 = 경계)"""
    pts = rng.random((count, 2)) * N
    y, x = np.mgrid[0:N, 0:N].astype(np.float32)
    d1 = np.full((N, N), 1e9, np.float32)
    d2 = d1.copy()
    wx = spectrum(1.6, 2, 40) * 7.0
    wy = spectrum(1.6, 2, 40) * 7.0
    for px, py in pts:
        dx = np.abs((x + wx - px + N * 0.5) % N - N * 0.5)
        dy = np.abs((y + wy - py + N * 0.5) % N - N * 0.5)
        d = np.hypot(dx, dy)
        d2 = np.where(d < d1, d1, np.minimum(d2, d))
        d1 = np.minimum(d1, d)
    return d2 - d1


large = spectrum(1.7, 1, 24)
mid = spectrum(1.2, 6, 90)
fine = spectrum(0.5, 60, 250)
pits = np.clip(spectrum(0.9, 14, 120) - 1.35, 0, None)              # 드문드문 패인 자국
edge = worley(16)
crack = np.exp(-(edge / 1.5) ** 2) * (spectrum(1.5, 1, 10) > 0.45)  # 일부만 금이 간다
stain = spectrum(1.4, 1, 60, (1.0, 7.0))                             # 세로로 흘러내린 물 자국

height = large * 1.9 + mid * 0.42 + fine * 0.05 - pits * 1.1 - crack * 1.6
gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 0.5
gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 0.5
k = 1.3
nz = 1.0 / np.sqrt(1.0 + (gx * k) ** 2 + (gy * k) ** 2)
tone = np.clip(0.5 + large * 0.09 + mid * 0.05 + stain * 0.13 + fine * 0.03, 0, 1)
cavity = np.clip(1.0 - pits * 0.55 - crack * 0.8, 0, 1)
out = np.stack([0.5 - gx * k * nz * 0.5, 0.5 + gy * k * nz * 0.5, tone, 0.004 + 0.996 * cavity], -1)
Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save("assets/textures/stone.png", optimize=True)
print("ok", height.std(), np.abs(gx * k).mean())
