#!/usr/bin/env python3
"""Writes index.html from the pictures in out/ and the numbers in out/bench.json and out/contrast.json."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
B = json.loads((ROOT / "out/bench.json").read_text())
C = json.loads((ROOT / "out/contrast.json").read_text())


def table(head, rows):
    h = "".join(f"<th>{c}</th>" for c in head)
    b = "".join("<tr>" + "".join(f"<td>{c}</td>" for c in r) + "</tr>" for r in rows)
    return f'<div class="scroll"><table><thead><tr>{h}</tr></thead><tbody>{b}</tbody></table></div>'


def opt(args, name, default=""):
    a = args.split()
    return a[a.index(name) + 1] if name in a else default


def key(r):
    what = opt(r["args"], "--what")
    what = what.replace("shot:", "moving shot: ") + (" (night)" if "--night" in r["args"] else "")
    return (opt(r["args"], "--res", "1920x1080"), opt(r["args"], "--level"), what)


groups = {}
for r in B["offscreen"]:
    groups.setdefault(key(r), []).append(r)
names = {"dial": "dial turning, rest still", "video": "video light playing (rest view)", "settle": "settle: 256 samples from scratch"}
frame_rows, settle_rows = [], []
for (res, level, what), runs in sorted(groups.items()):
    w = names.get(what.replace(" (night)", ""), what) + (" (night)" if what == "settle (night)" else "")
    if what.startswith("settle"):
        settle_rows.append([res, w, " · ".join(f"{x['settle_ms']:.0f}" for x in runs), " · ".join(f"{x['gpu_ms_median']:.2f}" for x in runs)])
        continue
    if level == "C" and what == "video":
        w = "video playing after settling (one extra pass)"
    frame_rows.append([res, level, w, " · ".join(f"{x['gpu_ms_median']:.2f}" for x in runs), " · ".join(f"{x['gpu_ms_p95']:.2f}" for x in runs),
                       " · ".join(f"{x['fps']:.0f}" for x in runs), f"{runs[0]['smi']['sm_mhz']:.0f}"])


def smi_row(label, s):
    return [label, "–", "–", f"{s['util_mean']:.0f}", f"{s['power_w_mean']:.0f}", f"{s['sm_mhz']:.0f}", s["pstate"], "–"]


win_rows = [smi_row("desktop only, prototype closed (before)", B["baseline_before"]),
            smi_row("desktop only (between the two parts)", B["baseline_sway"]),
            smi_row("desktop only (after)", B["baseline_after"])]
for r in B["window"]:
    s = r["smi"]
    fps = 0 if r["case"] == "at rest" else r["fps"]
    win_rows.append([f"{r['case']}, level {r['level']}, {r['res']}", r["level"], fps, f"{s['util_mean']:.0f}", f"{s['power_w_mean']:.0f}",
                     f"{s['sm_mhz']:.0f}", s["pstate"], r.get("vram_mib") or "–"])

contrast_rows = [[t, n, v["film_off"], v["film_on"], v["off"], f"{v['on_min']} – {v['on_max']}", f"+{(v['background_gain_max'] - 1) * 100:.0f}%"]
                 for t, d in C.items() for n, v in d.items()]

T_FRAMES = table(["size", "level", "what moves", "GPU ms median (run 1 · 2)", "GPU ms p95", "frames/s uncapped", "SM MHz"], frame_rows)
T_SETTLE = table(["size", "what", "wall ms to converge", "GPU ms per sample (median)"], settle_rows)
T_WIN = table(["case (window, vsync 60 Hz)", "level", "frames/s presented", "GPU util %", "board W", "SM MHz", "P-state", "VRAM MiB"], win_rows)
T_CONTRAST = table(["", "label", "film, light off", "film, light on", "level B, off", "level B, on (over the video)", "background brighter by, at most"], contrast_rows)

PAGE = """<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>omaplane: film look in real time</title>
<style>
:root{--bg:#e6e9ee;--fg:#1d222b;--mute:#586070;--card:#f1f3f6;--line:#c9ced8;--accent:#c4400f}
@media(prefers-color-scheme:dark){:root{--bg:#151a23;--fg:#e6e9ee;--mute:#9aa3b5;--card:#1d2330;--line:#333b4b;--accent:#ff7a45}}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--fg);font:16px/1.5 system-ui,sans-serif}
main{max-width:1500px;margin:0 auto;padding:16px}h1{font-size:1.5rem;margin:8px 0}h2{font-size:1.15rem;margin:32px 0 8px}
p{margin:8px 0;max-width:80ch}.mute{color:var(--mute);font-size:.9rem}
.bar{display:flex;flex-wrap:wrap;gap:8px 18px;margin:12px 0}.seg{display:flex;flex-wrap:wrap;gap:4px;align-items:center}
.seg b{font-size:.8rem;color:var(--mute);margin-right:4px;text-transform:uppercase;letter-spacing:.05em}
button{font:inherit;min-height:40px;padding:6px 14px;border-radius:10px;border:1px solid var(--line);background:var(--card);color:var(--fg);cursor:pointer}
button[aria-pressed=true]{border-color:var(--accent);color:var(--accent);font-weight:600}button:disabled{opacity:.35;cursor:default}
.cmp{position:relative;aspect-ratio:16/9;background:#000;border-radius:12px;overflow:hidden;touch-action:pan-y}
.cmp img{position:absolute;inset:0;width:100%;height:100%;display:block}
.cmp .line{position:absolute;top:0;bottom:0;width:2px;margin-left:-1px;background:var(--accent)}
.tag{position:absolute;top:8px;padding:2px 10px;border-radius:8px;background:rgba(0,0,0,.65);color:#fff;font-size:.85rem}
input[type=range]{width:100%;height:40px;accent-color:var(--accent)}
.grid{display:grid;gap:10px;grid-template-columns:repeat(auto-fit,minmax(340px,1fr))}
figure{margin:0}figure img,figure video{width:100%;display:block;border-radius:10px;background:#000}figcaption{font-size:.9rem;color:var(--mute);padding:4px 2px}
.scroll{overflow-x:auto}table{border-collapse:collapse;font-size:.85rem;width:100%;background:var(--card);border-radius:10px}
th,td{text-align:left;padding:6px 10px;border-bottom:1px solid var(--line);white-space:nowrap}th{color:var(--mute);font-weight:600}
li{margin:4px 0;max-width:90ch}
</style></head><body><main>
<h1>Does the film's look survive in real time?</h1>
<p>Same geometry, camera, materials and lights in both renderers. <b>Film</b> = Blender Cycles (path traced, seconds to minutes a frame).
<b>Real time</b> = Bevy 0.20.1 as host with our own wgpu passes, on the RTX 3090.</p>
<ul>
<li><b>A, plain:</b> sun shadow map and sky ambient, no ambient occlusion. Clearly not the film: hard shadow edges, flat slots, no contact shading.</li>
<li><b>B, full:</b> soft shadows from the sun and the area light, ambient occlusion and one bounce from a height field, depth of field. Very close to the film.</li>
<li><b>C, settle:</b> B while moving; once still it averages 256 jittered samples (about a second), then draws nothing. The closest on most shots; worse than B around the tilted screen.</li>
<li><b>D, live path tracing:</b> not attempted.</li>
</ul>

<h2>Film against real time</h2>
<p class="mute">Drag the slider under the picture: film on the left, real time on the right. Tap a small picture below to choose its level.</p>
<div class="bar" id="bar"></div>
<div class="cmp"><img id="rt" alt="real time"><img id="film" alt="film"><div class="line" id="line"></div>
<span class="tag" style="left:8px">Film (Cycles)</span><span class="tag" style="right:8px" id="tag"></span></div>
<input type="range" id="pos" min="0" max="100" value="50" aria-label="slider position">
<div class="grid" id="strip"></div>

<h2>Resting view next to the standard's 2D field</h2>
<p class="mute">Left: neumorphism-ui 1.2 preview (CSS). Right: the same kind of field as a 3D object, straight down, level C. The CSS crop is shown at its own size; the fields are not to the same scale.</p>
<div class="grid">
<figure><img src="out/standard/input-light.png" alt="standard, light"><figcaption>Standard, light</figcaption></figure>
<figure><a href="out/rt/rest-day-C.png"><img src="out/rt/rest-day-C.png" alt="resting view, day"></a><figcaption>3D, day</figcaption></figure>
<figure><img src="out/standard/input-dark.png" alt="standard, dark"><figcaption>Standard, dark</figcaption></figure>
<figure><a href="out/rt/rest-night-C.png"><img src="out/rt/rest-night-C.png" alt="resting view, night"></a><figcaption>3D, night</figcaption></figure>
</div>

<h2>Videos</h2>
<div class="grid">
<figure><video src="out/video/climate-B-day.mp4#t=0.1" controls muted loop playsinline></video><figcaption>Moving shot, level B, day</figcaption></figure>
<figure><video src="out/video/climate-B-night.mp4#t=0.1" controls muted loop playsinline></video><figcaption>Moving shot, level B, night</figcaption></figure>
<figure><video src="out/video/videolight-B-day.mp4#t=0.1" controls muted loop playsinline></video><figcaption>Video light, level B, day</figcaption></figure>
<figure><video src="out/video/videolight-B-night.mp4#t=0.1" controls muted loop playsinline></video><figcaption>Video light, level B, night</figcaption></figure>
<figure><video src="out/video/videolight-C-day.mp4#t=0.1" controls muted loop playsinline></video><figcaption>Video light over a settled picture, level C, day</figcaption></figure>
<figure><video src="out/video/videolight-C-night.mp4#t=0.1" controls muted loop playsinline></video><figcaption>Video light over a settled picture, level C, night</figcaption></figure>
</div>
<p class="mute">The screen is shown at brightness 1 but casts light at 12 times that. This exaggeration is applied to the film too; at true strength the spill on the neighbours is hard to see at all.</p>

<h2>What still differs from the film (B and C)</h2>
<ul>
<li>The side of the dial reflects less: the bright glossy band is weaker.</li>
<li>Thin gaps lose their fine detail: the contact line under the dial is bright where the film is dark.</li>
<li>Narrow key slots and the space under fader knobs are a little flatter and brighter.</li>
<li>Night: the orange reflections in thin grooves (visible in the habitat shot) are mostly missing, and flat surfaces are slightly darker or bluer.</li>
<li>Drop shadows under lettering are a little weaker.</li>
<li>The video light casts no shadows in real time, the screen slab gives no ambient occlusion under itself, and level C adds the video light without a bounce.</li>
<li><b>Level C around the tilted screen</b> (comms and resting view, day) is clearly darker than the film under the slab and on its lower side, with a small shading break at the corner. B is closer there.</li>
<li>Depth of field is a half-resolution blur; strongly blurred edges are less smooth than the film's.</li>
</ul>

<h2>Cost: GPU time per frame (timestamps, offscreen, uncapped)</h2>
<p class="mute">Every frame redraws everything; nothing is reused between frames. 16.7 ms is the budget at 60 Hz, 8.3 ms at 120 Hz. Memory use is in the window table.</p>
__FRAMES__
<h2>Level C: settling</h2>
__SETTLE__
<h2>Cost: the live window (headless compositor, vsync 60 Hz)</h2>
<p class="mute">Whole-GPU readings, sampled every 200 ms; other programs (a model server, dictation, the desktop) share the card, so compare with the desktop rows.
At rest the window presents no frames.</p>
__WIN__
<h2>Text contrast near the video light (resting view, WCAG ratio from pixels)</h2>
<p class="mute">Ink = darkest (day) or lightest (night) 3% of the label's box, background = median. Thin smoothed lettering measures lower than the nominal colours, so compare columns, not against 4.5:1 as an audit.</p>
__CONTRAST__
</main>
<script>
const Q = {view:["rest","mixer","climate","calc","habitat","comms"], time:["day","night"], level:["A","B","C"], dof:["on","off"], light:["on","off"]};
const NAMES = {view:"Shot", time:"Light", level:"Level", dof:"Depth of field", light:"Video light"};
const s = {view:"mixer", time:"day", level:"B", dof:"on", light:"on"};
const $ = id => document.getElementById(id);
function off(k){ return (k==="dof" && s.view==="rest") || (k==="light" && !["rest","comms"].includes(s.view)); }
function path(level){
  const nodof = s.view!=="rest" && s.dof==="off" ? "-nodof" : "";
  const nolight = !off("light") && s.light==="off" ? "-nolight" : "";
  return level ? `out/rt/${s.view}-${s.time}-${level}${nodof}${nolight}.png` : `out/cycles/${s.view}-${s.time}${nodof}${nolight}.png`;
}
function draw(){
  $("film").src = path(null); $("rt").src = path(s.level); $("tag").textContent = "Real time, level " + s.level;
  $("bar").innerHTML = Object.entries(Q).map(([k,v]) => `<div class="seg"><b>${NAMES[k]}</b>` + v.map(o =>
    `<button data-k="${k}" data-v="${o}" aria-pressed="${!off(k) && s[k]===o}" ${off(k)?"disabled":""}>${o}</button>`).join("") + `</div>`).join("");
  $("strip").innerHTML = [null,"A","B","C"].map(l => `<figure data-l="${l||""}"><a href="${path(l)}"><img src="${path(l)}" alt="${l||"film"}"></a><figcaption>${l?"Level "+l:"Film"} (tap for full size)</figcaption></figure>`).join("");
}
function slide(){ const p = $("pos").value; $("film").style.clipPath = `inset(0 ${100-p}% 0 0)`; $("line").style.left = p + "%"; }
$("bar").addEventListener("click", e => { const b = e.target.closest("button"); if(b){ s[b.dataset.k] = b.dataset.v; draw(); } });
$("pos").addEventListener("input", slide);
draw(); slide();
</script></body></html>
"""
for k, v in (("__FRAMES__", T_FRAMES), ("__SETTLE__", T_SETTLE), ("__WIN__", T_WIN), ("__CONTRAST__", T_CONTRAST)):
    PAGE = PAGE.replace(k, v)
(ROOT / "index.html").write_text(PAGE)
print("index.html written")
