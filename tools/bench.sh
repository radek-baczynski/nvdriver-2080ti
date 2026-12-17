#!/bin/bash
set -euo pipefail
if [[ $# != 1 || $1 != /* ]]; then echo "Supply an absolute path to the model" >&2; exit 1; fi
script_dir=$(cd "$(dirname "$0")" && pwd)
name="c18-bench-$(date +%Y%m%d-%H%M%S)"
model=$1
split=40,40,20
img=${LLAMA_IMAGE:-ghcr.io/ggml-org/llama.cpp:server-cuda}
test -f "$model"
mkdir -p "$script_dir/../build/bench"
cd "$script_dir/../build/bench"
test ! -e "$name.jsonl"
cid=$(sudo -n docker run --pull=never --detach --name "$name" --network none --read-only --tmpfs /tmp:rw,size=512m --cap-drop=ALL --security-opt=no-new-privileges --gpus all -e CUDA_DEVICE_ORDER=PCI_BUS_ID -v "$model:/model.gguf:ro" "$img" -m /model.gguf --host 127.0.0.1 --port 8080 -np 1 -c 4096 -ngl 999 -sm layer -ts "$split" --reasoning off --reasoning-budget 0 -lv 4 -b 512 -ub 256)
cleanup(){
 if test -n "${watcher:-}"; then kill "$watcher" 2>/dev/null || true; wait "$watcher" || true;fi
 sudo -n docker logs "$cid" >"$name.log" 2>&1 || true
 sudo -n docker stop -t 10 "$cid" >/dev/null || true
 sudo -n docker rm "$cid" >/dev/null || true
 tail -12 "$name.log" |cut -c1-195
}
trap cleanup EXIT
nvidia-smi --query-gpu=timestamp,index,name,memory.used,utilization.gpu,temperature.gpu,power.draw --format=csv,nounits -lms 500 >"$name.csv" 2>"$name.smi.err" &
watcher=$!
for i in {1..150};do
 if [[ $(sudo -n docker inspect --format '{{.State.Running}}' "$cid") != true ]]; then exit 3;fi
 if sudo -n docker exec "$cid" curl -sf --max-time 2 http://127.0.0.1:8080/health >/dev/null 2>&1;then
  sudo -n docker logs "$cid" 2>&1 |grep -E 'offloaded|model buffer size|KV buffer size|model type|model params|model size' |tail -14 || true
  sudo -n docker exec "$cid" /bin/sh -c 'test -z "$LD_PRELOAD" && test ! -e /tmp-pool.so && echo "clean container; no LD_PRELOAD or pool adapter"' |tee "$name.native"
  python3 -u "$script_dir/measure.py" "$name" |tee "$name.results"
  exit 0
 fi
 sleep 2
done
exit 4
