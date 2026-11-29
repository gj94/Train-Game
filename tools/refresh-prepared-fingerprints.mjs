// Re-record railway input fingerprints of the shipped prepared day WITHOUT
// replaying it, for edits that cannot change the prepared services (e.g. a
// new stock type no shipped service uses). Every changed input must be named
// with --allow and justified with --reason; any other change still fails.
// Usage: node tools/refresh-prepared-fingerprints.mjs --allow=sim/a.gd,sim/b.gd --reason="..."
import {readFile,writeFile,readdir} from 'node:fs/promises';
import {createHash} from 'node:crypto';
import assert from 'node:assert/strict';
import {PACK} from './install_overtake_day.mjs';
const sha=b=>createHash('sha256').update(b).digest('hex');
const folder='data/timetables/overtakes_v2';
const arg=name=>process.argv.find(a=>a.startsWith(`--${name}=`))?.slice(name.length+3);
const allow=(arg('allow')??'').split(',').filter(Boolean);
const reason=arg('reason');
assert.ok(allow.length&&reason,'Name the changed inputs (--allow) and why they cannot affect the day (--reason)');
const inputs=[];
async function walk(dir){for(const e of await readdir(dir,{withFileTypes:true})){const p=dir+'/'+e.name;if(e.isDirectory())await walk(p);else if(/\.(gd|json|bin|csv)$/.test(p))inputs.push(p);}}
await walk('sim');await walk('data/routes/kerala_coast');inputs.push(PACK);
const current={};
for(const path of inputs.sort()){const b=await readFile(path);current[path]=sha(path.endsWith('.bin')?b:b.toString('utf8').replaceAll('\r\n','\n'));}
const starts=JSON.parse(await readFile(folder+'/starts/catalogue.json'));
assert.deepEqual(Object.keys(current),Object.keys(starts.sources).sort(),'Inputs were added or removed: that needs a replay');
const changed=Object.keys(current).filter(p=>current[p]!==starts.sources[p]);
assert.deepEqual(changed.sort(),[...allow].sort(),'Changed inputs differ from --allow: '+changed.join(', '));
const sources=Object.fromEntries(Object.keys(starts.sources).map(p=>[p,current[p]]));
starts.sources=sources;
(starts.fingerprint_refreshes??=[]).push({date:new Date().toISOString().slice(0,10),paths:changed,reason});
const startBytes=Buffer.from(JSON.stringify(starts,null,2)+'\n');
const times=JSON.parse(await readFile(folder+'/times/catalogue.json'));
times.sources=sources;times.departure_catalogue_sha256=sha(startBytes);
const timeBytes=Buffer.from(JSON.stringify(times,null,2)+'\n');
const traffic=JSON.parse(await readFile(folder+'/starts/traffic.json'));
traffic.start_sha256=sha(startBytes);traffic.timeline_sha256=sha(timeBytes);
for(const file of ['audit.json','disturbed-audit.json']){
  const audit=JSON.parse(await readFile(folder+'/'+file));
  audit.sources=sources;
  await writeFile(folder+'/'+file,JSON.stringify(audit,null,2)+'\n');
}
await writeFile(folder+'/starts/catalogue.json',startBytes);
await writeFile(folder+'/times/catalogue.json',timeBytes);
await writeFile(folder+'/starts/traffic.json',JSON.stringify(traffic,null,2)+'\n');
console.log('Refreshed fingerprints for',changed.join(', '));
