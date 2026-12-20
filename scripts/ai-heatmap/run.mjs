import { spawn } from 'node:child_process';
import { execFileSync } from 'node:child_process';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { availableParallelism } from 'node:os';
import { basename, dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../../', import.meta.url));
const statusIds = ['none', 'burn', 'shock', 'virus', 'delay'];
const affinities = ['poor', 'neutral', 'favored'];
const usage = 'node scripts/ai-heatmap/run.mjs <出力ディレクトリ> [--gate] [--jobs <整数>]';

async function command(executable, args) {
  return new Promise((done, fail) => {
    const child = spawn(executable, args, { cwd:root, stdio:['ignore','pipe','pipe'] });
    // Hard matchups can consume the full step cap across thousands of trials.
    const timeout=setTimeout(()=>child.kill('SIGKILL'),1_200_000);
    let out='', err='';
    child.stdout.setEncoding('utf8').on('data', b => { out+=b; });
    child.stderr.setEncoding('utf8').on('data', b => { err+=b; });
    child.on('error', e => { clearTimeout(timeout); fail(e); });
    child.on('close', (code, signal) => {
      clearTimeout(timeout);
      if(code!==0 || /\b(?:SCRIPT ERROR|ERROR):|Assertion failed/.test(out+'\n'+err)) {
        fail(new Error('['+(signal??code)+'] '+executable+' '+args.join(' ')+'\n'+out+'\n'+err));
      } else done(out);
    });
  });
}

const argv=process.argv.slice(2);
if (!argv.length || argv.at(0)==='--help') {
  console.log(usage);
  process.exit(argv.length?0:2);
}
const out=resolve(argv[0]);
let gate=false, jobs=Math.min(8,availableParallelism());
for(let i=1;i<argv.length;i++){
  if(argv[i]==='--gate'){gate=true;continue;}
  if(argv[i]==='--jobs'&&/^\d+$/.test(argv[i+1]??'')){
    jobs=Number(argv[++i]);if(jobs>=1&&jobs<=32)continue;
  }
  throw new Error(usage);
}
const engine=process.env.GODOT_BIN||'godot';
if(!process.env.SKIP_GODOT_IMPORT) await command(engine,['--headless','--path',root,'--editor','--import']);
const list=await command(engine,['--headless','--path',root,'--script','res://tests/ai_heatmap_matrix.gd','--','--list']);
const sites=JSON.parse(list.split('\n').find(line=>line.startsWith('[')));
if(!Array.isArray(sites)||sites.length===0||sites.some(s=>!['optional','required'].includes(s.kind)||
 !Number.isInteger(s.id)||![1,2,3,4].includes(s.block)||typeof s.name!=='string')){
  throw new Error('AI一覧を取得できない');
}
const cases=[];
for(const mode of gate?['cap']:['cap','fixed']) for(const {kind,id,block,name} of sites){
  if(mode==='fixed'&&block===1)continue;
  for(const affinity of gate?['poor']:affinities) cases.push({mode,kind,id,block,name,affinity});
}
const results=[];
let cursor=0;
async function worker(){
  while(cursor<cases.length){
    const job=cases[cursor++];
    const raw=await command(engine,['--headless','--path',root,'--script','res://tests/ai_heatmap_matrix.gd','--',job.kind,String(job.id),job.mode,job.affinity,...(gate?['--endpoints']:[])]);
    const candidate=raw.split('\n').filter(x=>x.startsWith('{'));
    if(candidate.length!==1)throw new Error('測定結果を読めない: '+JSON.stringify(job));
    const r=JSON.parse(candidate[0]);
    if(r.name!==job.name||r.block!==job.block||r.kind!==job.kind||r.id!==job.id||Object.keys(r.builds).length!==statusIds.length||
      statusIds.some(status=>!Array.isArray(r.builds[status])||r.builds[status].length!==(gate?2:4)||r.builds[status].some(n=>!Number.isInteger(n)||n<0||n>120))){
      throw new Error('測定結果が条件と異なる: '+JSON.stringify(job));
    }
    results.push({...r,mode:job.mode,affinity:job.affinity});
    if(results.length%12===0 || results.length===cases.length)
      console.error('計測 '+results.length+'/'+cases.length);
  }
}
await Promise.all(Array.from({length:Math.min(jobs,cases.length)},worker));
results.sort((a,b)=>a.mode.localeCompare(b.mode)||a.block-b.block||a.kind.localeCompare(b.kind)||a.id-b.id||a.affinity.localeCompare(b.affinity));
await mkdir(out,{recursive:true});
let revision='未確認';
try{
  revision=execFileSync('git',['rev-parse','HEAD'], {cwd:root,encoding:'utf8',stdio:['ignore','pipe','ignore']}).trim();
  if(execFileSync('git',['status','--porcelain','--','game','data'], {cwd:root,encoding:'utf8'}).trim())revision+='（作業中のゲームデータ）';
}catch{}
const target=resolve(out,gate?'ai-heatmap-gate.json':'ai-heatmap.json');
await writeFile(target,JSON.stringify({revision,trials:120,sites:sites.length,results},null,2)+'\n');
if(gate){
  // REQ-051-S15: 低・高の端点はそれぞれ0%、10%以下とする。
  const rejected=results.filter(r=>Object.values(r.builds).some(v=>v[0]!==0||v[1]>12));
  if(rejected.length){
    for(const r of rejected)console.error(r.mode,r.name,JSON.stringify(r.builds));
    process.exitCode=1;
  }
  console.log('不利編成: '+(rejected.length?'失敗':'成功')+' ('+results.length+'条件 × 状態5種類)');
}else{
  const render=resolve(dirname(fileURLToPath(import.meta.url)),'render.cjs');
  await command(process.execPath,[render,target,out]);
  console.log(basename(target)+' と SIFT_AI勝率_状態切替.html を生成した');
}
