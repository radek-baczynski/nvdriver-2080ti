import json,sys,statistics,time,subprocess
from pathlib import Path
name=sys.argv[1]
def api(path,payload):
 data=json.dumps(payload).encode()
 cmd=['sudo','-n','docker','exec','-i',name,'curl','-fsS','--max-time','360','-H','Content-Type: application/json','-d','@-','http://127.0.0.1:8080/'+path]
 return json.loads(subprocess.check_output(cmd,input=data,timeout=375))
def request(prompt,n,ignore=True):
 t0=time.monotonic()
 resp=api("completion",dict(prompt=prompt,n_predict=n,cache_prompt=False,temperature=0,seed=1234,ignore_eos=ignore,stream=False))
 tm=resp['timings']
 result={k:round(tm[k],3) for k in ['prompt_n','prompt_ms','prompt_per_second','predicted_n','predicted_ms','predicted_per_second']};result['cached']=tm.get('cache_n',resp.get('tokens_cached',None) if 'tokens_evaluated' not in resp else None)
 result.update(wall_s=round(time.monotonic()-t0,3),text=resp['content'])
 print({k:v for k,v in result.items() if k!='text'},repr(result["text"][:75]),flush=True)
 return result
f=Path(name+'.jsonl')
def save(kind,result):
 with f.open('a') as out: print(json.dumps(dict(test=kind,**result),ensure_ascii=False),file=out)
warm=request("Complete this sentence with the city name. The capital city of Poland is",24,False)
save('warmup',warm)
text="Write a detailed technical guide for the engineers designing a reliable home server. Include a section on each of the following subjects, and examples with clear recommendations.\n"+''.join(f"{i}. Explain how to configure, test and maintain GPU inference servers, high speed networking, redundant storage, and cooling for round-the-clock operation. Discuss the measurements you would use to identify a bottleneck.\n" for i in range(1,28))
tokens=api('tokenize',dict(content=text,add_special=True))['tokens']
assert len(tokens)>=512
samples=[]
for i in range(3):
 res=request(tokens[:512],256)
 save('pp512-tg256',res)
 assert res['predicted_n']==256 and res['prompt_n']>=510
 samples.append(res)
print('medians',*[statistics.median(s[k] for s in samples) for k in ['prompt_per_second','predicted_per_second']],flush=True)
