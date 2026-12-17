"""Generate two local results pages from the public logs for 1200 x 630 screenshots."""
import csv
from pathlib import Path
import re
from statistics import median

root = Path(__file__).resolve().parents[1]
src = root / "results"
out = root / "build"
out.mkdir(exist_ok=True)

def read(name):
    return (src / name).read_text()

def table(name):
    return list(csv.DictReader(read(name).splitlines()))

style = """<!doctype html><html lang="en"><meta charset="utf-8">
<title>nvdriver-2080ti | Lab results</title>
<style>
*{box-sizing:border-box}body{margin:0;background:#0b141e;color:#eef6fa;font:25px/1.35 Arial,sans-serif}
main{width:1200px;height:630px;padding:45px 60px;position:relative;background:radial-gradient(ellipse at 98% -10%,#15384b,transparent 58%)}
header,footer,.row{display:flex;align-items:center;justify-content:space-between}
header,footer,small,.key{font:20px Menlo,monospace;color:#abbdcc}
header{letter-spacing:1px;color:#67edd1}header b{font-weight:400;color:#c2dfea}
h1{font-size:52px;line-height:1.12;letter-spacing:-1.6px;margin:32px 0 10px}
p{margin:0 0 35px;color:#b1c6d5}
.row{height:61px;gap:25px}.tag{width:220px}strong{font-variant-numeric:tabular-nums}
.track{height:20px;background:#213343;flex:1;border-radius:4px;overflow:hidden}
.bar{background:#80bffc;height:100%}.hi{background:#63ecd0}.row strong{width:162px;text-align:right}
footer{position:absolute;bottom:35px;left:60px;right:60px;font-size:18px;border-top:1px solid #334455;padding-top:20px}
aside{margin-top:24px;color:#72f2d5;font-weight:bold}
.grid{display:grid;grid-template-columns:1fr 1fr;gap:40px;margin-bottom:32px}
.metric{font-size:49px;letter-spacing:-1px;color:#67edd1;font-weight:bold}
.metric span{font-size:28px;letter-spacing:0}section{font-size:23px}
</style>"""

def page(name, label, title, lead, content, note):
    (out / (name + ".html")).write_text(style + f"""
<main><header>NVDRIVER / 2080 Ti <b>{label}</b></header>
<h1>{title}</h1><p>{lead}</p>{content}
<footer>github.com/radek-baczynski/nvdriver-2080ti<span>{note}</span></footer></main></html>""")

rows = ""
for r in table("capacity.csv"):
    if r["revision"] == "c16":
        continue
    size = int(r["reported_mib"])
    hi = "hi" if r["revision"] == "c18" else ""
    rows += f"""<div class="row"><div class="tag"><small>{r['revision']}</small> &nbsp; {r['excluded']}</div>
    <div class="track"><div class="bar {hi}" style="width:{size/22528*100}%"></div></div>
    <strong>{size/1024:g} GiB</strong></div>"""
size = int(re.search(r"PASS (\d+) MiB", read("single.log"))[1])
page("memory", "01 / VRAM", "Keeping 21.5 GiB on a faulty 22 GiB card",
     "Modified RTX 2080 Ti  ·  Reported capacity by exclusion rule  ·  22 GiB physical",
     rows + f"<aside>{size:,} MiB in one allocation passed 48 GPU rounds and a full CPU readback.</aside>",
     "One board  /  Experimental")

data = [r for r in table("inference.csv") if r["test"] == "pp512-tg256"]
pp, tg = [median(float(r[k + "_per_second"]) for r in data) for k in ("prompt", "predicted")]
sizes = re.findall(r"CUDA\d model buffer size =\s+([0-9.]+)", read("offload.log"))
assert len(data) == 3 and len(sizes) == 3 and "41/41" in read("offload.log")
page("inference", "02 / LLAMA.CPP", "A 24B MoE model across three GPUs",
     "LFM2.5-24B-A2B  ·  Q5_K_M  ·  Native CUDA VMM  ·  41/41 layers offloaded",
     f"""<div class="grid"><section><small>PROMPT / 512 tokens</small>
     <div class="metric">{pp:,.2f} <span>tok/s</span></div></section>
     <section><small>GENERATION / 256 tokens</small>
     <div class="metric">{tg:,.2f} <span>tok/s</span></div></section></div>
     <section>Model buffers in MiB &nbsp; · &nbsp; RTX 2080 Ti × 2 and RTX 3060</section>
     <div class="row">{"".join(f'<div><small>GPU {i}</small> &nbsp; {float(s):,.2f}</div>' for i,s in enumerate(sizes))}</div>
     <aside>Direct peer access verified between the two 2080 Ti cards only.</aside>""",
     "Median of 3 runs  /  No prompt cache")
