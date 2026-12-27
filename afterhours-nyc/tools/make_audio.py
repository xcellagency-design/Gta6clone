"""Original procedural sound set -> assets/audio/*.wav. Everything is synthesised; loops are
seamless because all filtering is circular (done in the frequency domain over the whole loop)."""
import wave
from pathlib import Path
import numpy as np
SR = 32000; O = Path("assets/audio"); O.mkdir(parents=True, exist_ok=True); R = np.random.default_rng(8)

def save(n, x, peak=.8):
    x = x - x.mean(); x = x/np.abs(x).max()*peak
    with wave.open(str(O/f"{n}.wav"), "wb") as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((x*32767).astype("<i2").tobytes())
    return x
def shape(x, f):  # multiply spectrum by f(freq)
    X = np.fft.rfft(x); return np.fft.irfft(X*f(np.fft.rfftfreq(len(x), 1/SR)), len(x))
def band(lo, hi, o=2): return lambda f: 1/np.sqrt(1+(lo/np.maximum(f, 1e-3))**(2*o))/np.sqrt(1+(f/hi)**(2*o))

def engine(rpm, load, firing=(4, (1.0, .90, 1.05, .94), (0, .012, -.010, .006)), body=((95, 2.2, 1.0), (210, 3.0, .75), (470, 3.5, .42, .20), (980, 4, .22, .07), (2100, 4, .09, .02)), drive=2.2):
    cyc = 120/rpm; n = max(4, round(1.1/cyc)); N = round(n*cyc*SR); t = np.arange(N)/SR; src = np.zeros(N)
    cyl, amp, jit = firing; amp, jit = np.array(amp), np.array(jit)
    for c in range(n):
        for k in range(cyl):  # even fire with small cylinder-to-cylinder differences
            p = (c+(k+jit[k])/cyl)*cyc*SR; i = int(p); a = amp[k]*(1+.05*R.normal()); w = int(SR*cyc/cyl*.42)
            s = np.sin(np.linspace(0, np.pi, w))**1.5; src[(i+np.arange(w)) % N] += a*s
    src -= src.mean()
    res = lambda f: sum(g/np.sqrt((1-(f/f0)**2)**2+(f/(q*f0))**2) for f0, q, *g_ in body for g in (g_[0] if load else g_[-1],))
    x = shape(src, res); x /= np.abs(x).max()
    nz = shape(R.normal(size=N), band(500, 3800 if load else 1600)); nz /= np.abs(nz).max(); env = np.abs(src)/np.abs(src).max()
    x = x + nz*(.05+.22*env)*(1.0 if load else .5); mech = shape(R.normal(size=N), band(2500, 6500))/3; x += mech*.02*(rpm/7000)
    return np.tanh(x*(drive if load else drive*.5))
for r in (900, 1800, 3000, 4300, 5700, 7100):
    save(f"engine_on_{r}", engine(r, True)); save(f"engine_off_{r}", engine(r, False), .6)
# ten cylinders at an even 72 degrees: a higher, tighter note with more upper harmonics
V10 = (10, (1.0, .93, 1.04, .95, 1.02, .92, 1.05, .96, .98, .94), (0, .010, -.008, .006, -.004, .009, -.010, .004, .007, -.006))
RV, R = R, np.random.default_rng(10)   # own random stream, so the other sounds stay as they were
for r in (1000, 2000, 3300, 4700, 6200, 7500, 8600):
    for on in (True, False): save(f"engine_v10_{'on' if on else 'off'}_{r}", engine(r, on, V10, ((120, 2.0, .8), (310, 2.6, .9, .7), (690, 3.2, .75, .32), (1450, 3.6, .48, .12), (3100, 4, .20, .04)), 2.6), .8 if on else .6)
R = RV
N = SR*2; T = np.arange(N)/SR
m = 1+.018*np.sin(2*np.pi*5*T)+.01*np.sin(2*np.pi*11.5*T); ph = 2*np.pi*np.cumsum(m)/SR
sq = sum(a*np.sin(round(f*2)/2*ph*1.0) for f, a in ((870, 1), (1310, .55), (1745, .4), (2630, .18))); g = .6+.4*shape(R.normal(size=N), band(3, 14))*8
w = .5-.5*np.cos(2*np.pi*np.arange(N)/N); mix = lambda x: x*w+np.roll(x, N//2)*(1-w)  # hide the FM wrap
save("squeal", mix(np.tanh(sq*np.clip(g, .2, 1.4)))*.8+shape(R.normal(size=N), band(700, 3000))*.35)
save("gravel", shape(R.normal(size=N)*(R.random(N) > .8), band(250, 2600)))
save("road", shape(R.normal(size=N), lambda f: band(45, 420, 1)(f)))
save("wind", shape(R.normal(size=N), lambda f: band(180, 1100, 1)(f))*(1+.25*np.sin(2*np.pi*T)))
save("wet", shape(R.normal(size=N), band(1500, 7000, 1)))
save("rain", shape(R.normal(size=SR*3), band(900, 8000, 1))+.8*shape((R.random(SR*3) > .9985)*R.normal(size=SR*3), band(1500, 6000))*6)
save("city", shape(R.normal(size=SR*4), lambda f: band(30, 160, 1)(f)))
def hit(d, f0, n0): t = np.arange(int(SR*d))/SR; return sum(np.exp(-t*k)*np.sin(2*np.pi*f*t) for f, k in ((f0, 14), (f0*2.3, 20), (f0*3.9, 30), (f0*6.1, 42)))+n0*np.exp(-t*26)*R.normal(size=len(t))
save("impact_heavy", hit(.9, 62, 1.2)); save("impact_light", hit(.4, 170, .8))
t = np.arange(int(SR*.10))/SR; save("shift", np.exp(-t*60)*(R.normal(size=len(t))*.6+np.sin(2*np.pi*140*t)))
def beep(f, d): t = np.arange(int(SR*d))/SR; return np.sin(2*np.pi*f*t)*np.minimum(1, t*200)*np.minimum(1, (d-t)*30)+.25*np.sin(4*np.pi*f*t)*np.exp(-t*8)
save("beep", beep(520, .16), .5); t = np.arange(int(SR*.62))/SR; save("horn", np.tanh(1.6*sum(np.sin(2*np.pi*f*k*t+k)/k**.8 for f in (415, 523) for k in range(1, 7)))*np.minimum(1, t*70)*np.minimum(1, (.62-t)*28), .7)  # two-tone car horn
save("go", beep(784, .5), .5); save("gate", beep(659, .09), .4); save("click", beep(1200, .03), .3)
if __name__ == "__main__":
    import glob
    for f in sorted(glob.glob("assets/audio/*.wav")):
        with wave.open(f) as q: x = np.frombuffer(q.readframes(q.getnframes()), "<i2")/32768
        X = np.abs(np.fft.rfft(x))**2; fr = np.fft.rfftfreq(len(x), 1/SR); print(f"{Path(f).name:24s} {len(x)/SR:5.2f}s rms {np.sqrt((x**2).mean()):.3f} centroid {(X*fr).sum()/X.sum():6.0f} Hz  peak {fr[X.argmax()]:6.1f} Hz  seam {abs(x[0]-x[-1]):.3f}")
