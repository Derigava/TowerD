import fs from 'node:fs';
import crypto from 'node:crypto';
import assert from 'node:assert/strict';
const read=x=>fs.readFileSync(x,'utf8');
const c=JSON.parse(read('data/catalog.json'));
assert.equal(read('preview/catalog.js'),'const C = '+JSON.stringify(c)+';\n');
assert.equal(new Set(c.legend.requires).size,9);
assert.equal(c.supplies.length,5);
assert.deepEqual(c.legend.requires,c.vows.map(x=>x.id));
for(let i=0;i<512;i++){
 const chosen=c.vows.filter((_,j)=>i&(1<<j)).map(v=>v.id);
 const pool=c.supplies.filter(x=>!x.exclude.some(y=>chosen.includes(y)));
 assert(pool.length>=3&&pool.every(x=>x.uses===1&&x.id!==c.legend.id));
}
const list=[];
for(const p of fs.readdirSync('assets',{recursive:true}).sort()){
 if(!/\.(png|svg)$/.test(p))continue;
 const file='assets/'+p,d=fs.readFileSync(file);
 const size=p.endsWith('.png')?[d.readUInt32BE(16),d.readUInt32BE(20)]:[128,128];
 const n=p.startsWith('small/')?96:p.startsWith('relics/')?512:128;
 assert.deepEqual(size,[n,n]);
 if(p.endsWith('.png'))assert.equal(d[25],6);
 list.push({file,size,sha256:crypto.createHash('sha256').update(d).digest('hex')});
}
for(const x of [...c.supplies,c.legend,{id:'pouch'}])for(const dir of ['small','relics'])assert(fs.existsSync('assets/'+dir+'/'+x.id+'.png'));
for(const x of c.vows)assert(fs.existsSync('assets/vows/'+x.id+'.svg'));
const rows=read('data/probe.csv').trim().split('\n').slice(1);
assert.equal(rows.length,25);
const out=JSON.stringify(list,null,2)+'\n';
if(process.argv.includes('--write'))fs.writeFileSync('data/assets.json',out);
else assert.equal(read('data/assets.json'),out);
console.log(list.length,'assets, 512 pools,',rows.filter(x=>x.includes(';8;')).length,'/25 openings');
