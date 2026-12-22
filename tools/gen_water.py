"""검은 수면의 잔물결 노멀을 만든다 (이음매 없이 반복). 실행: uv run --no-project --with numpy --with pillow python tools/gen_water.py
assets/textures/water.png : RG = 기울기 xy. 여러 방향에서 온 물결이 겹친 모양."""
import numpy as np
from PIL import Image

N = 512
rng = np.random.default_rng(77)
f = np.fft.fftfreq(N) * N
fx, fy = np.meshgrid(f, f)
r = np.maximum(np.hypot(fx, fy), 1e-6)
aim = np.abs(fy / r)                                                   # 길 방향으로 오는 물결이 주로 많다
amp = np.exp(-(r / 46.0) ** 1.3) * (r ** 1.1) / (1.0 + (r / 7.0) ** 2.6) * (0.25 + 0.75 * aim ** 2)
amp[0, 0] = 0.0
h = np.real(np.fft.ifft2(np.fft.fft2(rng.normal(size=(N, N))) * amp))
h /= h.std()
h = h + 0.16 * (h ** 2 - 1.0)                                          # 마루는 뾰족하게, 골은 넓게
gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5
gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5
s = 0.5 / (3.2 * max(gx.std(), gy.std()))
out = np.stack([0.5 + gx * s, 0.5 + gy * s, 0.5 + h * 0.13], -1)
Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8), "RGB").save("assets/textures/water.png", optimize=True)
print("ok", gx.std(), gy.std())
